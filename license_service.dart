import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../firebase_options.dart';
import 'admin_analytics_service.dart';

enum LicenseState {
  unconfigured,
  unauthenticated,
  activeTrial,
  activeSubscription,
  expired,
  suspended,
}

class UserLicenseInfo {
  final String uid;
  final String email;
  final String displayName;
  final String firstName;
  final String lastName;
  final String phone;
  final String jobTitle;
  final String institution;
  final String country;
  final String interfaceLanguage;
  final LicenseState state;
  final bool isAdmin;
  final bool isLifetime;
  final String planName;
  final DateTime? createdAt;
  final DateTime? trialStartsAt;
  final DateTime? trialEndsAt;
  final DateTime? subscriptionEndsAt;
  final DateTime? purchasedAt;
  final DateTime? lastSeenAt;
  final String? licenseCode;
  final DateTime? serverNow;

  const UserLicenseInfo({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.state,
    this.firstName = '',
    this.lastName = '',
    this.phone = '',
    this.jobTitle = '',
    this.institution = '',
    this.country = '',
    this.interfaceLanguage = '',
    this.isAdmin = false,
    this.isLifetime = false,
    this.planName = '',
    this.createdAt,
    this.trialStartsAt,
    this.trialEndsAt,
    this.subscriptionEndsAt,
    this.purchasedAt,
    this.lastSeenAt,
    this.licenseCode,
    this.serverNow,
  });

  bool get isPurchased => state == LicenseState.activeSubscription;
  bool get isInTrial => state == LicenseState.activeTrial;
  bool get isExpired => state == LicenseState.expired;
  bool get isSuspended => state == LicenseState.suspended;

  /// Only paid subscribers and admins can grade multiple sheets in a single batch.
  /// Trial users can grade one sheet at a time during their 7-day trial.
  bool get canBatchGrade => isPurchased || isAdmin;

  bool get hasAccess =>
      state == LicenseState.activeTrial ||
      state == LicenseState.activeSubscription ||
      state == LicenseState.unconfigured ||
      isAdmin;

  DateTime? get effectiveExpiresAt =>
      state == LicenseState.activeSubscription ? subscriptionEndsAt : trialEndsAt;

  int get daysRemaining {
    if (isLifetime) return 9999;
    final exp = effectiveExpiresAt;
    final now = serverNow ?? DateTime.now();
    if (exp == null) return 0;
    final diff = exp.difference(now);
    if (diff.isNegative) return 0;
    return (diff.inHours / 24).ceil().clamp(0, 9999);
  }
}

class LicenseKeyRecord {
  final String code;
  final int durationDays; // 0 = lifetime
  final String planLabel;
  final bool active;
  final String? usedByEmail;
  final DateTime? createdAt;
  final DateTime? usedAt;

  const LicenseKeyRecord({
    required this.code,
    required this.durationDays,
    required this.planLabel,
    required this.active,
    this.usedByEmail,
    this.createdAt,
    this.usedAt,
  });
}

/// Manages Firebase Auth, 7-day server-verified trial, activation keys,
/// and admin license controls.
class LicenseService {
  LicenseService._();
  static final LicenseService instance = LicenseService._();

  static const int trialDurationDays = 7;

  bool _initialized = false;
  bool get isFirebaseReady => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    if (!DefaultFirebaseOptions.isConfigured) {
      _initialized = false;
      return;
    }
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 6));
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  User? get currentUser => _initialized ? _auth.currentUser : null;

  Stream<User?> authStateChanges() {
    if (!_initialized) return const Stream.empty();
    return _auth.authStateChanges();
  }

  /// Registers a new user and starts their 7-day server-time trial.
  Future<UserLicenseInfo> registerWithEmail({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String jobTitle,
    required String institution,
    required String country,
    required String interfaceLanguage,
    required String password,
  }) async {
    _ensureReady();
    final fullName = '${firstName.trim()} ${lastName.trim()}'.trim();
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(fullName);

    final docRef = _db.collection('users').doc(user.uid);
    await docRef.set({
      'email': email.trim().toLowerCase(),
      'displayName': fullName,
      'firstName': firstName.trim(),
      'lastName': lastName.trim(),
      'phone': phone.trim(),
      'jobTitle': jobTitle.trim(),
      'institution': institution.trim(),
      'country': country.trim(),
      'interfaceLanguage': interfaceLanguage.trim(),
      'status': 'trial',
      'isAdmin': false,
      'isLifetime': false,
      'planName': 'تجربة مجانية ($trialDurationDays أيام)',
      'createdAt': FieldValue.serverTimestamp(),
      'trialStartsAt': FieldValue.serverTimestamp(),
      'lastSeenAt': FieldValue.serverTimestamp(),
    });

    await AdminAnalyticsService.instance.logActivity(
      action: 'تسجيل مستخدم جديد',
      details:
          '$fullName (${email.trim().toLowerCase()}) — ${institution.trim()} / ${country.trim()} / ${phone.trim()}',
      actorEmailOverride: email.trim().toLowerCase(),
    );

    return fetchCurrentLicense();
  }

  Future<UserLicenseInfo> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _ensureReady();
    final cleanEmail = email.trim().toLowerCase();
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final info = await fetchCurrentLicense();
    await AdminAnalyticsService.instance.logActivity(
      action: 'تسجيل دخول مستخدم',
      details: info.displayName.trim().isNotEmpty
          ? '${info.displayName} ($cleanEmail)'
          : cleanEmail,
      actorEmailOverride: cleanEmail,
    );
    return info;
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    await _auth.signOut();
  }

  /// Verifies the logged-in user's license strictly against Firestore server time.
  Future<UserLicenseInfo> fetchCurrentLicense() async {
    if (!_initialized) {
      return const UserLicenseInfo(
        uid: 'local',
        email: '',
        displayName: 'وضع المعاينة المحلي',
        state: LicenseState.unconfigured,
      );
    }

    final user = _auth.currentUser;
    if (user == null) {
      return const UserLicenseInfo(
        uid: '',
        email: '',
        displayName: '',
        state: LicenseState.unauthenticated,
      );
    }

    final docRef = _db.collection('users').doc(user.uid);

    // Stamp server time so we always compare expiry against authoritative server clock
    await docRef.set(
      {
        'email': (user.email ?? '').toLowerCase(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    final snap = await docRef.get(const GetOptions(source: Source.server));
    var data = snap.data() ?? <String, dynamic>{};

    // Ensure trialStartsAt exists for any pre-existing auth user
    if (data['trialStartsAt'] == null) {
      await docRef.set(
        {
          'displayName': user.displayName ?? '',
          'status': 'trial',
          'isAdmin': false,
          'isLifetime': false,
          'planName': 'تجربة مجانية ($trialDurationDays أيام)',
          'createdAt': FieldValue.serverTimestamp(),
          'trialStartsAt': FieldValue.serverTimestamp(),
          'lastSeenAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      final refreshed =
          await docRef.get(const GetOptions(source: Source.server));
      data = refreshed.data() ?? <String, dynamic>{};
    }

    return _parseUserDoc(user.uid, data);
  }

  UserLicenseInfo _parseUserDoc(
    String uid,
    Map<String, dynamic> data, {
    DateTime? nowOverride,
  }) {
    final email = (data['email'] ?? '').toString();
    final displayName = (data['displayName'] ?? '').toString();
    final firstName = (data['firstName'] ?? '').toString();
    final lastName = (data['lastName'] ?? '').toString();
    final phone = (data['phone'] ?? '').toString();
    final jobTitle = (data['jobTitle'] ?? '').toString();
    final institution = (data['institution'] ?? '').toString();
    final country = (data['country'] ?? '').toString();
    final interfaceLanguage = (data['interfaceLanguage'] ?? '').toString();
    final status = (data['status'] ?? 'trial').toString();
    final isAdmin = data['isAdmin'] == true;
    final isLifetime = data['isLifetime'] == true;
    final planName = (data['planName'] ?? '').toString();
    final licenseCode = data['licenseCode']?.toString();

    final createdAt = _asDateTime(data['createdAt']);
    final lastSeenAt = _asDateTime(data['lastSeenAt']);
    final purchasedAt = _asDateTime(data['purchasedAt']);
    final referenceNow = nowOverride ?? lastSeenAt ?? DateTime.now();
    final trialStartsAt =
        _asDateTime(data['trialStartsAt']) ?? createdAt ?? referenceNow;
    final trialEndsAt = _asDateTime(data['trialEndsAt']) ??
        trialStartsAt.add(const Duration(days: trialDurationDays));
    final subscriptionEndsAt = _asDateTime(data['subscriptionEndsAt']);

    LicenseState state;
    if (status == 'suspended' && !isAdmin) {
      state = LicenseState.suspended;
    } else if (isLifetime ||
        (subscriptionEndsAt != null &&
            subscriptionEndsAt.isAfter(referenceNow))) {
      state = LicenseState.activeSubscription;
    } else if (trialEndsAt.isAfter(referenceNow)) {
      state = LicenseState.activeTrial;
    } else {
      state = LicenseState.expired;
    }

    return UserLicenseInfo(
      uid: uid,
      email: email,
      displayName: displayName,
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      jobTitle: jobTitle,
      institution: institution,
      country: country,
      interfaceLanguage: interfaceLanguage,
      state: state,
      isAdmin: isAdmin,
      isLifetime: isLifetime,
      planName: planName,
      createdAt: createdAt,
      trialStartsAt: trialStartsAt,
      trialEndsAt: trialEndsAt,
      subscriptionEndsAt: subscriptionEndsAt,
      purchasedAt: purchasedAt,
      lastSeenAt: lastSeenAt,
      licenseCode: licenseCode,
      serverNow: referenceNow,
    );
  }

  /// Redeems a single-use activation code inside an atomic Firestore transaction.
  Future<UserLicenseInfo> redeemLicenseKey(String rawCode) async {
    _ensureReady();
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('يرجى تسجيل الدخول أولاً.');
    }

    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      throw Exception('يرجى إدخال كود التفعيل.');
    }

    final keyRef = _db.collection('license_keys').doc(code);
    final userRef = _db.collection('users').doc(user.uid);

    await _db.runTransaction((tx) async {
      final keySnap = await tx.get(keyRef);
      if (!keySnap.exists) {
        throw Exception('كود التفعيل غير صحيح.');
      }
      final keyData = keySnap.data()!;
      if (keyData['active'] != true || keyData['usedBy'] != null) {
        throw Exception('هذا الكود مستخدم مسبقاً أو غير صالح.');
      }

      final durationDays = (keyData['durationDays'] as num?)?.toInt() ?? 30;
      final planLabel = (keyData['planLabel'] ?? 'اشتراك مفعّل').toString();

      final userSnap = await tx.get(userRef);
      final userData = userSnap.data() ?? <String, dynamic>{};
      final currentSubEnd = _asDateTime(userData['subscriptionEndsAt']);
      final now = DateTime.now().toUtc();
      final baseDate = (currentSubEnd != null && currentSubEnd.isAfter(now))
          ? currentSubEnd
          : now;

      tx.update(keyRef, {
        'active': false,
        'usedBy': user.uid,
        'usedByEmail': (user.email ?? '').toLowerCase(),
        'usedAt': FieldValue.serverTimestamp(),
      });

      if (durationDays <= 0) {
        tx.set(
          userRef,
          {
            'status': 'active',
            'isLifetime': true,
            'planName': planLabel,
            'licenseCode': code,
            'purchasedAt': FieldValue.serverTimestamp(),
            'lastSeenAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      } else {
        final newEnd = baseDate.add(Duration(days: durationDays));
        tx.set(
          userRef,
          {
            'status': 'active',
            'isLifetime': false,
            'planName': planLabel,
            'licenseCode': code,
            'purchasedAt': FieldValue.serverTimestamp(),
            'subscriptionEndsAt': Timestamp.fromDate(newEnd),
            'lastSeenAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
    });

    await AdminAnalyticsService.instance.logActivity(
      action: 'تفعيل كود اشتراك',
      details: 'تم استخدام الكود $code',
      actorEmailOverride: (user.email ?? '').toLowerCase(),
    );

    return fetchCurrentLicense();
  }

  // ==================== ADMIN METHODS ====================

  Future<List<UserLicenseInfo>> adminListUsers() async {
    _ensureReady();
    final snap = await _db
        .collection('users')
        .limit(200)
        .get(const GetOptions(source: Source.server));
    final now = DateTime.now();
    final list = snap.docs
        .map((d) => _parseUserDoc(d.id, d.data(), nowOverride: now))
        .toList();
    list.sort((a, b) {
      final aDate = a.createdAt ?? a.lastSeenAt ?? DateTime(2000);
      final bDate = b.createdAt ?? b.lastSeenAt ?? DateTime(2000);
      return bDate.compareTo(aDate);
    });
    return list;
  }

  Future<void> adminUpdateUserAccess({
    required String targetUid,
    int? grantDays,
    bool? setLifetime,
    bool? suspend,
  }) async {
    _ensureReady();
    final ref = _db.collection('users').doc(targetUid);
    if (suspend == true) {
      await ref.set(
        {'status': 'suspended'},
        SetOptions(merge: true),
      );
      return;
    }
    if (setLifetime == true) {
      await ref.set(
        {
          'status': 'active',
          'isLifetime': true,
          'planName': 'ترخيص دائم (مدى الحياة)',
          'purchasedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return;
    }
    if (grantDays != null && grantDays > 0) {
      final newEnd = DateTime.now().toUtc().add(Duration(days: grantDays));
      await ref.set(
        {
          'status': 'active',
          'isLifetime': false,
          'planName': 'اشتراك ($grantDays يوم)',
          'purchasedAt': FieldValue.serverTimestamp(),
          'subscriptionEndsAt': Timestamp.fromDate(newEnd),
        },
        SetOptions(merge: true),
      );
    }
  }

  Future<LicenseKeyRecord> adminGenerateLicenseKey({
    required int durationDays,
    required String planLabel,
  }) async {
    _ensureReady();
    final code = _generateReadableCode();
    await _db.collection('license_keys').doc(code).set({
      'code': code,
      'durationDays': durationDays,
      'planLabel': planLabel,
      'active': true,
      'usedBy': null,
      'usedByEmail': null,
      'createdAt': FieldValue.serverTimestamp(),
      'usedAt': null,
    });
    return LicenseKeyRecord(
      code: code,
      durationDays: durationDays,
      planLabel: planLabel,
      active: true,
      createdAt: DateTime.now(),
    );
  }

  Future<List<LicenseKeyRecord>> adminListLicenseKeys() async {
    _ensureReady();
    final snap = await _db
        .collection('license_keys')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get(const GetOptions(source: Source.server));
    return snap.docs.map((d) {
      final data = d.data();
      return LicenseKeyRecord(
        code: (data['code'] ?? d.id).toString(),
        durationDays: (data['durationDays'] as num?)?.toInt() ?? 30,
        planLabel: (data['planLabel'] ?? '').toString(),
        active: data['active'] == true,
        usedByEmail: data['usedByEmail']?.toString(),
        createdAt: _asDateTime(data['createdAt']),
        usedAt: _asDateTime(data['usedAt']),
      );
    }).toList();
  }

  static String _generateReadableCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    String chunk() =>
        List.generate(4, (_) => chars[rng.nextInt(chars.length)]).join();
    return 'EXM-${chunk()}-${chunk()}-${chunk()}';
  }

  static DateTime? _asDateTime(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  void _ensureReady() {
    if (!_initialized) {
      throw Exception(
        'لم يتم ربط إعدادات Firebase بعد. يرجى إضافة بيانات مشروع Firebase أولاً.',
      );
    }
  }
}
