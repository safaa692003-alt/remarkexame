import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'license_service.dart';

class SiteOverviewStats {
  final int totalVisits;
  final int totalExams;
  final int totalGradedPapers;

  const SiteOverviewStats({
    required this.totalVisits,
    required this.totalExams,
    required this.totalGradedPapers,
  });
}

class SiteVisitRecord {
  final String id;
  final DateTime visitedAt;
  final String userEmail;
  final String platform;

  const SiteVisitRecord({
    required this.id,
    required this.visitedAt,
    required this.userEmail,
    required this.platform,
  });
}

class SiteActivityRecord {
  final String id;
  final DateTime timestamp;
  final String action;
  final String details;
  final String actorEmail;

  const SiteActivityRecord({
    required this.id,
    required this.timestamp,
    required this.action,
    required this.details,
    required this.actorEmail,
  });
}

/// Manages:
/// - Independent Admin Username & Password (stored SHA-256 hashed in Firestore, changeable anytime)
/// - Website/App Visit history (`site_visits`)
/// - Site Changes / Activity logs (`activity_logs`)
/// - Global counters for Visits, Exams, and Graded Papers (`site_stats/overview`)
class AdminAnalyticsService {
  AdminAnalyticsService._();
  static final AdminAnalyticsService instance = AdminAnalyticsService._();

  static const String defaultAdminUsername = 'admin';
  static const String defaultAdminPassword = 'Admin@2026';
  static const String _hashSalt = 'smart_exam_grader_admin_v1::';

  bool _visitLoggedThisSession = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  bool get _ready => LicenseService.instance.isFirebaseReady;

  String get _currentPlatformLabel {
    if (kIsWeb) return 'الويب (متصفح)';
    return switch (defaultTargetPlatform) {
      TargetPlatform.windows => 'حاسوب (Windows)',
      TargetPlatform.android => 'هاتف (Android)',
      TargetPlatform.iOS => 'هاتف (iOS)',
      TargetPlatform.macOS => 'حاسوب (macOS)',
      TargetPlatform.linux => 'حاسوب (Linux)',
      _ => 'غير محدد',
    };
  }

  String get _currentActorEmail =>
      LicenseService.instance.currentUser?.email ?? 'زائر';

  // ==================== ADMIN CREDENTIALS ====================

  /// Ensures `admin_config/credentials` exists (with default credentials on first use)
  /// and verifies [username] & [password].
  Future<bool> verifyAdminCredentials({
    required String username,
    required String password,
  }) async {
    final cleanUser = username.trim().toLowerCase();
    final passHash = _sha256Hex('$_hashSalt$password');

    if (!_ready) {
      return cleanUser == defaultAdminUsername &&
          password == defaultAdminPassword;
    }

    final docRef = _db.collection('admin_config').doc('credentials');
    final snap = await docRef.get(const GetOptions(source: Source.server));

    if (!snap.exists || snap.data() == null) {
      // Seed default credentials once on first admin login attempt
      final defaultHash = _sha256Hex('$_hashSalt$defaultAdminPassword');
      await docRef.set({
        'username': defaultAdminUsername,
        'passwordHash': defaultHash,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return cleanUser == defaultAdminUsername && passHash == defaultHash;
    }

    final data = snap.data()!;
    final storedUser = (data['username'] ?? defaultAdminUsername)
        .toString()
        .trim()
        .toLowerCase();
    final storedHash = (data['passwordHash'] ?? '').toString();

    return cleanUser == storedUser && passHash == storedHash;
  }

  Future<String> getCurrentAdminUsername() async {
    if (!_ready) return defaultAdminUsername;
    final snap = await _db
        .collection('admin_config')
        .doc('credentials')
        .get(const GetOptions(source: Source.server));
    return (snap.data()?['username'] ?? defaultAdminUsername).toString();
  }

  Future<void> updateAdminCredentials({
    required String currentPassword,
    required String newUsername,
    required String newPassword,
  }) async {
    final cleanNewUser = newUsername.trim().toLowerCase();
    if (cleanNewUser.length < 3) {
      throw Exception('اسم المستخدم يجب أن يكون 3 أحرف على الأقل.');
    }
    if (newPassword.length < 6) {
      throw Exception('كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل.');
    }

    final currentUsername = await getCurrentAdminUsername();
    final valid = await verifyAdminCredentials(
      username: currentUsername,
      password: currentPassword,
    );
    if (!valid) {
      throw Exception('كلمة المرور الحالية غير صحيحة.');
    }

    if (!_ready) {
      throw Exception('يرجى ربط Firebase أولاً لحفظ بيانات الإدارة.');
    }

    await _db.collection('admin_config').doc('credentials').set({
      'username': cleanNewUser,
      'passwordHash': _sha256Hex('$_hashSalt$newPassword'),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await logActivity(
      action: 'تحديث بيانات الإدارة',
      details: 'تم تغيير اسم المستخدم أو كلمة المرور الخاصة بلوحة التحكم ($cleanNewUser)',
    );
  }

  // ==================== VISITS & ACTIVITY LOGGING ====================

  /// Logs a site visit once per app session.
  Future<void> logSiteVisit({String? emailOverride}) async {
    if (!_ready || _visitLoggedThisSession) return;
    _visitLoggedThisSession = true;

    try {
      final email = (emailOverride ?? _currentActorEmail).trim();
      await _db.collection('site_visits').add({
        'visitedAt': FieldValue.serverTimestamp(),
        'userEmail': email.isEmpty ? 'زائر' : email,
        'platform': _currentPlatformLabel,
      });
      await _db.collection('site_stats').doc('overview').set(
        {
          'totalVisits': FieldValue.increment(1),
          'lastVisitAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // Never block app startup if analytics write fails
    }
  }

  /// Logs a change/activity event on the site and optionally adjusts exam/paper counters.
  Future<void> logActivity({
    required String action,
    required String details,
    int examDelta = 0,
    int gradedPaperDelta = 0,
    String? actorEmailOverride,
  }) async {
    if (!_ready) return;
    try {
      final actor = (actorEmailOverride ?? _currentActorEmail).trim();
      await _db.collection('activity_logs').add({
        'timestamp': FieldValue.serverTimestamp(),
        'action': action,
        'details': details,
        'actorEmail': actor.isEmpty ? 'زائر' : actor,
      });

      if (examDelta != 0 || gradedPaperDelta != 0) {
        final updates = <String, dynamic>{
          'lastActivityAt': FieldValue.serverTimestamp(),
        };
        if (examDelta != 0) {
          updates['totalExams'] = FieldValue.increment(examDelta);
        }
        if (gradedPaperDelta != 0) {
          updates['totalGradedPapers'] = FieldValue.increment(gradedPaperDelta);
        }
        await _db
            .collection('site_stats')
            .doc('overview')
            .set(updates, SetOptions(merge: true));
      }
    } catch (_) {
      // Non-fatal analytics error
    }
  }

  // ==================== ADMIN READ QUERIES ====================

  Future<SiteOverviewStats> fetchOverviewStats() async {
    if (!_ready) {
      return const SiteOverviewStats(
        totalVisits: 0,
        totalExams: 0,
        totalGradedPapers: 0,
      );
    }
    final snap = await _db
        .collection('site_stats')
        .doc('overview')
        .get(const GetOptions(source: Source.server));
    final data = snap.data() ?? <String, dynamic>{};
    return SiteOverviewStats(
      totalVisits: ((data['totalVisits'] as num?)?.toInt() ?? 0).clamp(0, 99999999),
      totalExams: ((data['totalExams'] as num?)?.toInt() ?? 0).clamp(0, 99999999),
      totalGradedPapers:
          ((data['totalGradedPapers'] as num?)?.toInt() ?? 0).clamp(0, 99999999),
    );
  }

  Future<List<SiteVisitRecord>> fetchRecentVisits({int limit = 150}) async {
    if (!_ready) return const [];
    final snap = await _db
        .collection('site_visits')
        .orderBy('visitedAt', descending: true)
        .limit(limit)
        .get(const GetOptions(source: Source.server));

    return snap.docs.map((d) {
      final data = d.data();
      final ts = data['visitedAt'];
      return SiteVisitRecord(
        id: d.id,
        visitedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
        userEmail: (data['userEmail'] ?? 'زائر').toString(),
        platform: (data['platform'] ?? 'الويب').toString(),
      );
    }).toList();
  }

  Future<List<SiteActivityRecord>> fetchRecentActivities({
    int limit = 150,
  }) async {
    if (!_ready) return const [];
    final snap = await _db
        .collection('activity_logs')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get(const GetOptions(source: Source.server));

    return snap.docs.map((d) {
      final data = d.data();
      final ts = data['timestamp'];
      return SiteActivityRecord(
        id: d.id,
        timestamp: ts is Timestamp ? ts.toDate() : DateTime.now(),
        action: (data['action'] ?? '').toString(),
        details: (data['details'] ?? '').toString(),
        actorEmail: (data['actorEmail'] ?? 'زائر').toString(),
      );
    }).toList();
  }

  Future<void> deleteActivity(String activityId) async {
    if (!_ready) return;
    await _db.collection('activity_logs').doc(activityId).delete();
  }

  Future<int> clearAllActivities() async {
    if (!_ready) return 0;
    int deletedCount = 0;
    while (true) {
      final snap = await _db
          .collection('activity_logs')
          .limit(400)
          .get(const GetOptions(source: Source.server));
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      deletedCount += snap.docs.length;
      if (snap.docs.length < 400) break;
    }
    return deletedCount;
  }

  // ==================== PURE DART SHA-256 ====================

  static String _sha256Hex(String input) {
    final bytes = utf8.encode(input);
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    int h0 = 0x6a09e667;
    int h1 = 0xbb67ae85;
    int h2 = 0x3c6ef372;
    int h3 = 0xa54ff53a;
    int h4 = 0x510e527f;
    int h5 = 0x9b05688c;
    int h6 = 0x1f83d9ab;
    int h7 = 0x5be0cd19;

    final bitLen = bytes.length * 8;
    final padded = <int>[...bytes, 0x80];
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    for (int i = 56; i >= 0; i -= 8) {
      padded.add((bitLen >> i) & 0xff);
    }

    int rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

    final w = List<int>.filled(64, 0);
    for (int offset = 0; offset < padded.length; offset += 64) {
      for (int i = 0; i < 16; i++) {
        w[i] = (padded[offset + i * 4] << 24) |
            (padded[offset + i * 4 + 1] << 16) |
            (padded[offset + i * 4 + 2] << 8) |
            padded[offset + i * 4 + 3];
      }
      for (int i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (int i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    String hex(int v) => (v & 0xffffffff).toRadixString(16).padLeft(8, '0');
    return '${hex(h0)}${hex(h1)}${hex(h2)}${hex(h3)}${hex(h4)}${hex(h5)}${hex(h6)}${hex(h7)}';
  }
}
