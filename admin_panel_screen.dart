import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../services/admin_analytics_service.dart';
import '../services/landing_media_service.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../widgets/language_switcher_button.dart';
import 'admin_login_screen.dart';
import 'auth_screen.dart';
import 'home_screen.dart';
import 'landing_screen.dart';
import 'subscription_screen.dart';

enum _UserFilter { all, purchased, trial, expired, suspended }

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<UserLicenseInfo> _users = [];
  List<LicenseKeyRecord> _keys = [];
  SiteOverviewStats _overviewStats = const SiteOverviewStats(
    totalVisits: 0,
    totalExams: 0,
    totalGradedPapers: 0,
  );
  List<SiteVisitRecord> _visits = [];
  List<SiteActivityRecord> _activities = [];
  LandingMediaConfig _media = LandingMediaService.instance.notifier.value;
  bool _loading = true;
  bool _savingMedia = false;
  bool _deletingActivities = false;
  String? _licenseError;
  String? _analyticsError;
  _UserFilter _userFilter = _UserFilter.all;
  final TextEditingController _userSearchCtrl = TextEditingController();
  String _userSearchQuery = '';

  static const _gradientPresets = <(String, int, int)>[
    ('أزرق سماوي', 0xFF1D4ED8, 0xFF0284C7),
    ('أخضر فيروزي', 0xFF0F766E, 0xFF0D9488),
    ('بنفسجي عصري', 0xFF4F46E5, 0xFF7C3AED),
    ('أخضر زمردي', 0xFF059669, 0xFF10B981),
    ('كحلي داكن', 0xFF0F172A, 0xFF1E3A8A),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _licenseError = null;
      _analyticsError = null;
    });

    LandingMediaConfig loadedMedia = _media;
    try {
      loadedMedia = await LandingMediaService.instance.loadMedia(
        forceRefresh: true,
      );
    } catch (_) {}

    SiteOverviewStats stats = _overviewStats;
    List<SiteVisitRecord> visits = _visits;
    List<SiteActivityRecord> activities = _activities;
    String? analyticsErr;
    try {
      final analyticsResults = await Future.wait([
        AdminAnalyticsService.instance.fetchOverviewStats(),
        AdminAnalyticsService.instance.fetchRecentVisits(limit: 150),
        AdminAnalyticsService.instance.fetchRecentActivities(limit: 150),
      ]);
      stats = analyticsResults[0] as SiteOverviewStats;
      visits = analyticsResults[1] as List<SiteVisitRecord>;
      activities = analyticsResults[2] as List<SiteActivityRecord>;
    } catch (e) {
      analyticsErr = 'تعذر تحميل سجل الزيارات والنشاط: $e';
    }

    List<UserLicenseInfo> users = _users;
    List<LicenseKeyRecord> keys = _keys;
    String? licErr;
    try {
      final results = await Future.wait([
        LicenseService.instance.adminListUsers(),
        LicenseService.instance.adminListLicenseKeys(),
      ]);
      users = results[0] as List<UserLicenseInfo>;
      keys = results[1] as List<LicenseKeyRecord>;
    } catch (e) {
      licErr = 'تعذر تحميل بيانات المستخدمين والأكواد: $e';
    }

    if (!mounted) return;
    setState(() {
      _media = loadedMedia;
      _overviewStats = stats;
      _visits = visits;
      _activities = activities;
      _analyticsError = analyticsErr;
      _users = users;
      _keys = keys;
      _licenseError = licErr;
      _loading = false;
    });
  }

  Future<void> _showFirebaseAdminSignInDialog() async {
    final formKey = GlobalKey<FormState>();
    final emailCtrl = TextEditingController(
      text: LicenseService.instance.currentUser?.email ?? '',
    );
    final passCtrl = TextEditingController();
    bool obscure = true;
    bool signingIn = false;
    String? dialogError;

    final signedIn = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(
                    'تسجيل دخول حساب المدير (Firebase)',
                    'Firebase Admin Account Sign-In',
                  ),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(
                        'أدخل البريد الإلكتروني وكلمة المرور لحساب المدير المفعّل لديه حقل isAdmin = true في قاعدة بيانات Firestore.',
                        'Enter the email and password of your admin account (with isAdmin = true in Firestore).',
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (dialogError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          dialogError!,
                          style: TextStyle(
                            color: Colors.red.shade800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tr('البريد الإلكتروني', 'Email'),
                        prefixIcon: const Icon(Icons.email_outlined),
                      ),
                      validator: (v) =>
                          (v == null || !v.trim().contains('@'))
                              ? tr(
                                  'يرجى إدخال بريد إلكتروني صحيح',
                                  'Please enter a valid email',
                                )
                              : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: passCtrl,
                      obscureText: obscure,
                      decoration: InputDecoration(
                        labelText: tr('كلمة المرور', 'Password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setDialogState(() => obscure = !obscure),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (v) => (v == null || v.length < 6)
                          ? tr(
                              'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
                              'Password must be at least 6 characters',
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: signingIn ? null : () => Navigator.pop(ctx, false),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: signingIn
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        signingIn = true;
                        dialogError = null;
                      });
                      try {
                        final info = await LicenseService.instance.signInWithEmail(
                          email: emailCtrl.text,
                          password: passCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        if (!info.isAdmin) {
                          setDialogState(() {
                            signingIn = false;
                            dialogError = tr(
                              'تم تسجيل الدخول بنجاح بحساب (${info.email})، لكن حقل isAdmin في Firestore لا يزال false. يرجى تعديله إلى true من Firebase Console ثم المحاولة مجدداً.',
                              'Signed in as (${info.email}), but isAdmin is still false in Firestore. Please set isAdmin to true in Firebase Console.',
                            );
                          });
                          return;
                        }
                        Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() {
                          signingIn = false;
                          dialogError = tr(
                            'فشل تسجيل الدخول: $e',
                            'Sign-in failed: $e',
                          );
                        });
                      }
                    },
              icon: signingIn
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.login_rounded, size: 18),
              label: Text(tr('تسجيل الدخول', 'Sign In')),
            ),
          ],
        ),
      ),
    );

    emailCtrl.dispose();
    passCtrl.dispose();

    if (signedIn == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'تم تفعيل صلاحية المدير بنجاح، جارٍ تحديث البيانات...',
              'Admin access verified. Refreshing data...',
            ),
          ),
        ),
      );
      await _loadAll();
    }
  }

  Future<void> _generateKey(int days, String label) async {
    try {
      final record = await LicenseService.instance.adminGenerateLicenseKey(
        durationDays: days,
        planLabel: label,
      );
      await Clipboard.setData(ClipboardData(text: record.code));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إنشاء الكود ونسخه: ${record.code} ($label)'),
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل إنشاء الكود: $e')),
      );
    }
  }

  Future<void> _updateUser(
    UserLicenseInfo user, {
    int? days,
    bool? lifetime,
    bool? suspend,
  }) async {
    try {
      await LicenseService.instance.adminUpdateUserAccess(
        targetUid: user.uid,
        grantDays: days,
        setLifetime: lifetime,
        suspend: suspend,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث صلاحية ${user.email}')),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل التحديث: $e')),
      );
    }
  }

  Future<void> _persistMedia(
    LandingMediaConfig next, {
    required String successMessage,
  }) async {
    setState(() {
      _savingMedia = true;
      _media = next;
    });
    try {
      await LandingMediaService.instance.saveMedia(
        next,
        logDetails: successMessage,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم الحفظ محلياً، لكن تعذر التزامن مع السحابة (تأكد من تحديث قواعد Firestore): $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingMedia = false);
    }
  }

  Future<String?> _pickImageAsDataUri() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      return LandingMediaService.encodeImageBytesToDataUri(bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر اختيار الصورة: $e')),
        );
      }
      return null;
    }
  }

  Future<void> _showImageSlideDialog({
    LandingImageSlide? existing,
    int? index,
  }) async {
    final formKey = GlobalKey<FormState>();
    final badgeCtrl = TextEditingController(
      text: existing?.stepBadge ?? 'الخطوة ${_media.images.length + 1}',
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final highlightsCtrl = TextEditingController(
      text: existing != null ? existing.highlights.join('، ') : '',
    );
    final imageUrlCtrl = TextEditingController(text: existing?.imageUrl ?? '');
    int colorStart = existing?.colorStart ?? _gradientPresets.first.$2;
    int colorEnd = existing?.colorEnd ?? _gradientPresets.first.$3;

    final saved = await showDialog<LandingImageSlide>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewWidget = LandingMediaService.buildImageFromSource(
            imageUrlCtrl.text,
            fit: BoxFit.cover,
            width: double.infinity,
            height: 150,
          );
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              existing == null
                  ? 'إضافة صورة / شريحة جديدة'
                  : 'تعديل الصورة / الشريحة',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 480,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (previewWidget != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            children: [
                              SizedBox(
                                width: double.infinity,
                                height: 150,
                                child: previewWidget,
                              ),
                              Positioned(
                                top: 6,
                                left: 6,
                                child: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: Colors.black54,
                                  child: IconButton(
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.close,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                    tooltip: 'إزالة الصورة',
                                    onPressed: () {
                                      setDialogState(() {
                                        imageUrlCtrl.clear();
                                      });
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final uri = await _pickImageAsDataUri();
                                if (uri != null) {
                                  setDialogState(() {
                                    imageUrlCtrl.text = uri;
                                  });
                                }
                              },
                              icon: const Icon(Icons.upload_file_rounded),
                              label: const Text('رفع صورة من الجهاز'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: imageUrlCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'أو رابط الصورة المباشر (اختياري)',
                          hintText: 'https://example.com/image.jpg',
                          prefixIcon: Icon(Icons.link_rounded),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: badgeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الشارة (مثال: الخطوة 1)',
                          prefixIcon: Icon(Icons.label_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'العنوان الرئيسي',
                          prefixIcon: Icon(Icons.title_rounded),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'يرجى إدخال العنوان'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'الوصف',
                          alignLabelWithHint: true,
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'يرجى إدخال الوصف'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: highlightsCtrl,
                        decoration: const InputDecoration(
                          labelText: 'النقاط المميزة (افصل بينها بفاصلة ،)',
                          hintText: 'سرعة عالية، دقة 99%، تصدير Excel',
                          prefixIcon: Icon(Icons.check_circle_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'لون الخلفية:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final preset in _gradientPresets)
                            ChoiceChip(
                              label: Text(preset.$1),
                              selected: colorStart == preset.$2 &&
                                  colorEnd == preset.$3,
                              avatar: CircleAvatar(
                                backgroundColor: Color(preset.$2),
                                radius: 8,
                              ),
                              onSelected: (_) {
                                setDialogState(() {
                                  colorStart = preset.$2;
                                  colorEnd = preset.$3;
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  final highlights = highlightsCtrl.text
                      .split(RegExp(r'[,،\n]'))
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList();
                  final item = LandingImageSlide(
                    id: existing?.id ??
                        'img_${DateTime.now().millisecondsSinceEpoch}',
                    stepBadge: badgeCtrl.text.trim().isEmpty
                        ? 'ميزة'
                        : badgeCtrl.text.trim(),
                    title: titleCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    highlights: highlights,
                    imageUrl: imageUrlCtrl.text.trim(),
                    colorStart: colorStart,
                    colorEnd: colorEnd,
                  );
                  Navigator.pop(ctx, item);
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );

    badgeCtrl.dispose();
    titleCtrl.dispose();
    descCtrl.dispose();
    highlightsCtrl.dispose();
    imageUrlCtrl.dispose();

    if (saved == null) return;
    final list = List<LandingImageSlide>.from(_media.images);
    if (index != null && index >= 0 && index < list.length) {
      list[index] = saved;
      await _persistMedia(
        _media.copyWith(images: list),
        successMessage: 'تم تعديل الشريحة "${saved.title}" بنجاح',
      );
    } else {
      list.add(saved);
      await _persistMedia(
        _media.copyWith(images: list),
        successMessage: 'تمت إضافة الشريحة "${saved.title}" بنجاح',
      );
    }
  }

  Future<void> _showVideoDialog({
    LandingVideoItem? existing,
    int? index,
  }) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final videoUrlCtrl = TextEditingController(text: existing?.videoUrl ?? '');
    final thumbUrlCtrl =
        TextEditingController(text: existing?.thumbnailUrl ?? '');

    final saved = await showDialog<LandingVideoItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final tempVideo = LandingVideoItem(
            id: 'preview',
            title: titleCtrl.text,
            description: descCtrl.text,
            videoUrl: videoUrlCtrl.text,
            thumbnailUrl: thumbUrlCtrl.text,
          );
          final thumbPreview = LandingMediaService.buildImageFromSource(
            tempVideo.effectiveThumbnailUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            height: 150,
          );
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              existing == null ? 'إضافة فيديو جديد' : 'تعديل الفيديو',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 480,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (thumbPreview != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: double.infinity,
                            height: 150,
                            child: thumbPreview,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'عنوان الفيديو',
                          prefixIcon: Icon(Icons.ondemand_video_rounded),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'يرجى إدخال عنوان الفيديو'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'وصف الفيديو',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: videoUrlCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'رابط الفيديو (YouTube أو Google Drive أو MP4)',
                          hintText: 'https://www.youtube.com/watch?v=...',
                          prefixIcon: Icon(Icons.link_rounded),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final uri = await _pickImageAsDataUri();
                          if (uri != null) {
                            setDialogState(() {
                              thumbUrlCtrl.text = uri;
                            });
                          }
                        },
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('رفع صورة مصغرة للفيديو (اختياري)'),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: thumbUrlCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'أو رابط الصورة المصغرة (تلقائي ليوتيوب)',
                          prefixIcon: Icon(Icons.photo_outlined),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  final item = LandingVideoItem(
                    id: existing?.id ??
                        'vid_${DateTime.now().millisecondsSinceEpoch}',
                    title: titleCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    videoUrl: videoUrlCtrl.text.trim(),
                    thumbnailUrl: thumbUrlCtrl.text.trim(),
                  );
                  Navigator.pop(ctx, item);
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );

    titleCtrl.dispose();
    descCtrl.dispose();
    videoUrlCtrl.dispose();
    thumbUrlCtrl.dispose();

    if (saved == null) return;
    final list = List<LandingVideoItem>.from(_media.videos);
    if (index != null && index >= 0 && index < list.length) {
      list[index] = saved;
      await _persistMedia(
        _media.copyWith(videos: list),
        successMessage: 'تم تعديل الفيديو "${saved.title}" بنجاح',
      );
    } else {
      list.add(saved);
      await _persistMedia(
        _media.copyWith(videos: list),
        successMessage: 'تمت إضافة الفيديو "${saved.title}" بنجاح',
      );
    }
  }

  Future<void> _deleteImageSlide(int index) async {
    if (_media.images.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب الإبقاء على شريحة واحدة على الأقل في المعرض.'),
        ),
      );
      return;
    }
    final list = List<LandingImageSlide>.from(_media.images);
    final removed = list.removeAt(index);
    await _persistMedia(
      _media.copyWith(images: list),
      successMessage: 'تم حذف الشريحة "${removed.title}"',
    );
  }

  Future<void> _moveImageSlide(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= _media.images.length) return;
    final list = List<LandingImageSlide>.from(_media.images);
    final item = list.removeAt(index);
    list.insert(target, item);
    await _persistMedia(
      _media.copyWith(images: list),
      successMessage: 'تم تحديث ترتيب الصور',
    );
  }

  Future<void> _deleteVideo(int index) async {
    if (_media.videos.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب الإبقاء على فيديو واحد على الأقل، أو يمكنك تعديله.'),
        ),
      );
      return;
    }
    final list = List<LandingVideoItem>.from(_media.videos);
    final removed = list.removeAt(index);
    await _persistMedia(
      _media.copyWith(videos: list),
      successMessage: 'تم حذف الفيديو "${removed.title}"',
    );
  }

  Future<void> _resetMediaDefaults() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استعادة الوسائط الافتراضية'),
        content: const Text(
          'هل تريد استعادة الصور والفيديوهات الافتراضية للصفحة الرئيسية؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _persistMedia(
        LandingMediaService.defaultConfig,
        successMessage: 'تمت استعادة الصور والفيديوهات الافتراضية',
      );
    }
  }

  static const UserLicenseInfo _adminPreviewLicense = UserLicenseInfo(
    uid: 'admin-preview',
    email: 'admin@nzremark.com',
    displayName: 'Admin',
    state: LicenseState.activeSubscription,
    isAdmin: true,
    isLifetime: true,
    planName: 'Admin Unlimited',
  );

  void _openAdminPreviewPage(String label, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/saranoza-panel'),
        builder: (_) => _AdminPreviewShell(
          pageLabel: label,
          child: page,
        ),
      ),
    );
  }

  void _openAdminHomeDirect() {
    _openAdminPreviewPage(
      tr('التطبيق الرئيسي (صلاحية المدير)', 'Main App (Admin Access)'),
      HomeScreen(
        license: _adminPreviewLicense,
        onSignedOut: () {
          if (mounted) Navigator.pop(context);
        },
      ),
    );
  }

  Future<void> _showAdminPagesPortal() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFF1D4ED8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(
                        'دخول ومراجعة جميع صفحات التطبيق (خاص بالمدير)',
                        'Admin Full Page Access & Review Portal',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                tr(
                  'اختر أي صفحة لمراجعتها وتجربتها مباشرة بصلاحيات المدير الكاملة، مع شريط علوي للعودة إلى لوحة التحكم في أي وقت.',
                  'Open any page directly with full admin privileges and a top bar to return to the Admin Panel anytime.',
                ),
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              _AdminPortalTile(
                icon: Icons.dashboard_rounded,
                color: const Color(0xFF1D4ED8),
                title: tr(
                  'التطبيق الرئيسي (دخول مباشر بصلاحية المدير)',
                  'Main App Dashboard (Direct Admin Access)',
                ),
                subtitle: tr(
                  'إنشاء الامتحانات، طباعة الأوراق، التصحيح، والنتائج بدون قيود',
                  'Create exams, print OMR sheets, scan & grade, and view results freely',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAdminHomeDirect();
                },
              ),
              const SizedBox(height: 8),
              _AdminPortalTile(
                icon: Icons.web_rounded,
                color: const Color(0xFF0D9488),
                title: tr(
                  'الصفحة الرئيسية للموقع (Landing Page)',
                  'Public Landing Page',
                ),
                subtitle: tr(
                  'مراجعة الواجهة الترحيبية، المعرض، الفيديو، والتبديل بين اللغات',
                  'Review hero banner, showcase gallery, promo video, and language toggle',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAdminPreviewPage(
                    tr('الصفحة الرئيسية للموقع', 'Landing Page'),
                    LandingScreen(
                      onEnterApp: _openAdminHomeDirect,
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              _AdminPortalTile(
                icon: Icons.person_add_alt_1_rounded,
                color: const Color(0xFF7C3AED),
                title: tr(
                  'صفحة تسجيل البيانات والدخول (Registration & Login)',
                  'Registration & Sign-In Page',
                ),
                subtitle: tr(
                  'مراجعة نموذج بيانات المستخدمين (الاسم، الهاتف، المؤسسة، الدولة...)',
                  'Review the 2-column registration form and login screen',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAdminPreviewPage(
                    tr('صفحة التسجيل والدخول', 'Registration & Login'),
                    AuthScreen(
                      onAuthenticated: (_) => _openAdminHomeDirect(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              _AdminPortalTile(
                icon: Icons.vpn_key_rounded,
                color: const Color(0xFFD97706),
                title: tr(
                  'صفحة الاشتراك وتفعيل الكود (Subscription)',
                  'Subscription & License Activation Page',
                ),
                subtitle: tr(
                  'مراجعة شاشة انتهاء التجربة وإدخال كود التفعيل',
                  'Review the trial-expired and license key redemption screen',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAdminPreviewPage(
                    tr('صفحة الاشتراك والتفعيل', 'Subscription Page'),
                    SubscriptionScreen(
                      license: const UserLicenseInfo(
                        uid: 'preview-expired',
                        email: 'preview@nzremark.com',
                        displayName: 'Preview User',
                        state: LicenseState.expired,
                      ),
                      canDismiss: true,
                      onLicenseUpdated: (_) {},
                      onSignedOut: () => Navigator.pop(context),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(tr('لوحة تحكم المدير والصلاحيات', 'Admin Control Panel')),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton.tonalIcon(
              onPressed: _showAdminPagesPortal,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: Text(tr('مراجعة الصفحات', 'Review Pages')),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Center(child: LanguageSwitcherButton(compact: true)),
          ),
          if (_savingMedia)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'تسجيل الخروج من لوحة التحكم',
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  settings: const RouteSettings(name: '/saranoza-panel'),
                  builder: (_) => const AdminLoginScreen(),
                ),
              );
            },
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: [
            Tab(text: 'المستخدمون (${_users.length})'),
            Tab(text: 'الزيارات والنشاط (${_activities.length})'),
            Tab(text: 'أكواد التفعيل (${_keys.length})'),
            Tab(
              text:
                  'الصور والفيديوهات (${_media.images.length + _media.videos.length})',
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildUsersTab(),
                _buildAnalyticsTab(),
                _buildKeysTab(),
                _buildMediaTab(),
              ],
            ),
    );
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'غير مسجل';
    return DateFormat('yyyy/MM/dd - hh:mm a', 'ar').format(dt.toLocal());
  }

  String _formatShortDate(DateTime? dt) {
    if (dt == null) return 'غير مسجل';
    return DateFormat('yyyy/MM/dd', 'ar').format(dt.toLocal());
  }

  LicenseKeyRecord? _findRedeemedKeyForUser(UserLicenseInfo user) {
    final email = user.email.trim().toLowerCase();
    if (email.isEmpty) return null;
    for (final k in _keys) {
      if (!k.active && (k.usedByEmail ?? '').trim().toLowerCase() == email) {
        return k;
      }
    }
    return null;
  }

  Widget _buildPermissionErrorCard(String errorText) {
    final currentEmail = LicenseService.instance.currentUser?.email;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_person_outlined,
                    size: 52,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr(
                      'مطلوب تسجيل دخول حساب المدير في Firebase',
                      'Firebase Admin Sign-In Required',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    currentEmail != null && currentEmail.isNotEmpty
                        ? tr(
                            'الحساب المسجّل حالياً: $currentEmail\nيرجى التأكد أن حقل isAdmin = true لهذا الحساب في Firestore، أو سجّل الدخول بحساب المدير.',
                            'Currently signed in as: $currentEmail\nEnsure isAdmin = true in Firestore, or sign in with an admin account.',
                          )
                        : tr(
                            'لعرض قائمة المستخدمين وأكواد التفعيل، يرجى تسجيل الدخول بحساب المدير (الذي يحمل isAdmin = true في Firestore).',
                            'To view users and license keys, sign in with your Firebase admin account (isAdmin = true in Firestore).',
                          ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _showFirebaseAdminSignInDialog,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: Text(
                          tr(
                            'تسجيل دخول حساب المدير',
                            'Sign In as Admin',
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _loadAll,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(tr('إعادة المحاولة', 'Retry')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    errorText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteSingleActivity(SiteActivityRecord activity) async {
    if (_deletingActivities) return;
    setState(() => _deletingActivities = true);
    try {
      await AdminAnalyticsService.instance.deleteActivity(activity.id);
      if (!mounted) return;
      setState(() {
        _activities = _activities.where((x) => x.id != activity.id).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('تم حذف النشاط بنجاح.', 'Activity deleted successfully.'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final isPerm = e.toString().contains('permission-denied');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPerm
                ? tr(
                    'يتطلب حذف النشاطات تسجيل الدخول بحساب المدير في Firebase أولاً.',
                    'Deleting activities requires Firebase Admin sign-in.',
                  )
                : tr('فشل حذف النشاط: $e', 'Failed to delete activity: $e'),
          ),
          action: isPerm
              ? SnackBarAction(
                  label: tr('تسجيل الدخول', 'Sign In'),
                  onPressed: _showFirebaseAdminSignInDialog,
                )
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingActivities = false);
    }
  }

  Future<void> _confirmAndClearAllActivities() async {
    if (_deletingActivities || _activities.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.delete_sweep_rounded, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('حذف جميع النشاطات', 'Clear All Activities'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          tr(
            'هل أنت متأكد من حذف جميع سجلات النشاطات نهائياً؟ لا يمكن التراجع عن هذه العملية.',
            'Are you sure you want to permanently delete all activity logs? This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever_rounded, size: 18),
            label: Text(tr('نعم، حذف الكل', 'Yes, Delete All')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deletingActivities = true);
    try {
      final count = await AdminAnalyticsService.instance.clearAllActivities();
      if (!mounted) return;
      setState(() => _activities = []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'تم حذف $count نشاط بنجاح.',
              'Deleted $count activity logs successfully.',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final isPerm = e.toString().contains('permission-denied');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPerm
                ? tr(
                    'يتطلب حذف النشاطات تسجيل الدخول بحساب المدير في Firebase أولاً.',
                    'Deleting activities requires Firebase Admin sign-in.',
                  )
                : tr(
                    'فشل حذف النشاطات: $e',
                    'Failed to clear activities: $e',
                  ),
          ),
          action: isPerm
              ? SnackBarAction(
                  label: tr('تسجيل الدخول', 'Sign In'),
                  onPressed: _showFirebaseAdminSignInDialog,
                )
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingActivities = false);
    }
  }

  Widget _buildAnalyticsTab() {
    if (_analyticsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_analyticsError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loadAll,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(tr('إعادة المحاولة', 'Retry')),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                final cardWidth = isWide
                    ? (constraints.maxWidth - 30) / 4
                    : (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'إجمالي الزيارات',
                      count: _overviewStats.totalVisits,
                      subtitle: 'عدد مرات فتح الموقع/التطبيق',
                      icon: Icons.visibility_rounded,
                      color: const Color(0xFF1D4ED8),
                      selected: false,
                      onTap: () {},
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'إجمالي الاختبارات',
                      count: _overviewStats.totalExams,
                      subtitle: 'الاختبارات المنشأة',
                      icon: Icons.assignment_outlined,
                      color: const Color(0xFF0F766E),
                      selected: false,
                      onTap: () {},
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'الأوراق المصححة',
                      count: _overviewStats.totalGradedPapers,
                      subtitle: 'أوراق الطلاب المصححة',
                      icon: Icons.fact_check_outlined,
                      color: Colors.green.shade700,
                      selected: false,
                      onTap: () {},
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'النشاطات المسجلة',
                      count: _activities.length,
                      subtitle: 'آخر ${_activities.length} عملية',
                      icon: Icons.history_rounded,
                      color: const Color(0xFF7C3AED),
                      selected: false,
                      onTap: () {},
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),

            // ===== RECENT ACTIVITIES =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          color: Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'سجل نشاطات المستخدمين (${_activities.length})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (_activities.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _deletingActivities
                                ? null
                                : _confirmAndClearAllActivities,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            icon: _deletingActivities
                                ? SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.red.shade700,
                                    ),
                                  )
                                : const Icon(
                                    Icons.delete_sweep_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              tr('حذف جميع النشاطات', 'Clear All'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_activities.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'لا توجد نشاطات مسجلة بعد.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _activities.length > 50
                            ? 50
                            : _activities.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final a = _activities[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF1D4ED8)
                                  .withValues(alpha: 0.10),
                              child: const Icon(
                                Icons.event_note_rounded,
                                size: 19,
                                color: Color(0xFF1D4ED8),
                              ),
                            ),
                            title: Text(
                              a.action,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (a.details.isNotEmpty)
                                  Text(
                                    a.details,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                const SizedBox(height: 2),
                                Text(
                                  '${a.actorEmail} • ${_formatDate(a.timestamp)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                            trailing: IconButton(
                              tooltip: tr('حذف هذا النشاط', 'Delete activity'),
                              onPressed: _deletingActivities
                                  ? null
                                  : () => _deleteSingleActivity(a),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: Colors.red.shade600,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ===== RECENT VISITS =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.public_rounded,
                          color: Color(0xFF0F766E),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'آخر الزيارات (${_visits.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_visits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'لا توجد زيارات مسجلة بعد.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _visits.length > 50 ? 50 : _visits.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final v = _visits[index];
                          return ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            leading: const Icon(
                              Icons.devices_rounded,
                              size: 20,
                              color: Color(0xFF0F766E),
                            ),
                            title: Text(
                              v.userEmail,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            subtitle: Text(
                              '${v.platform} • ${_formatDate(v.visitedAt)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab() {
    if (_licenseError != null) {
      return _buildPermissionErrorCard(_licenseError!);
    }
    if (_users.isEmpty) {
      return const Center(child: Text('لا يوجد مستخدمون مسجلون بعد.'));
    }

    final purchasedUsers = _users.where((u) => u.isPurchased).toList();
    final lifetimeCount = purchasedUsers.where((u) => u.isLifetime).length;
    final trialUsers = _users.where((u) => u.isInTrial).toList();
    final expiredUsers = _users.where((u) => u.isExpired).toList();
    final suspendedUsers = _users.where((u) => u.isSuspended).toList();

    final query = _userSearchQuery.trim().toLowerCase();
    final filteredUsers = _users.where((u) {
      final matchesFilter = switch (_userFilter) {
        _UserFilter.all => true,
        _UserFilter.purchased => u.isPurchased,
        _UserFilter.trial => u.isInTrial,
        _UserFilter.expired => u.isExpired,
        _UserFilter.suspended => u.isSuspended,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return u.displayName.toLowerCase().contains(query) ||
          u.email.toLowerCase().contains(query) ||
          u.planName.toLowerCase().contains(query);
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ===== SUMMARY STATS CARDS =====
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                final cardWidth = isWide
                    ? (constraints.maxWidth - 30) / 4
                    : (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'اشتروا التطبيق',
                      count: purchasedUsers.length,
                      subtitle: lifetimeCount > 0
                          ? 'منهم $lifetimeCount ترخيص دائم'
                          : 'اشتراكات مفعّلة',
                      icon: Icons.workspace_premium_rounded,
                      color: Colors.green.shade700,
                      selected: _userFilter == _UserFilter.purchased,
                      onTap: () => setState(() {
                        _userFilter = _userFilter == _UserFilter.purchased
                            ? _UserFilter.all
                            : _UserFilter.purchased;
                      }),
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'في مرحلة التجربة',
                      count: trialUsers.length,
                      subtitle:
                          'فترة مجانية (${LicenseService.trialDurationDays} أيام)',
                      icon: Icons.hourglass_top_rounded,
                      color: Colors.blue.shade700,
                      selected: _userFilter == _UserFilter.trial,
                      onTap: () => setState(() {
                        _userFilter = _userFilter == _UserFilter.trial
                            ? _UserFilter.all
                            : _UserFilter.trial;
                      }),
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'انتهت الصلاحية',
                      count: expiredUsers.length,
                      subtitle: 'بحاجة لتجديد أو شراء',
                      icon: Icons.timer_off_outlined,
                      color: Colors.orange.shade800,
                      selected: _userFilter == _UserFilter.expired,
                      onTap: () => setState(() {
                        _userFilter = _userFilter == _UserFilter.expired
                            ? _UserFilter.all
                            : _UserFilter.expired;
                      }),
                    ),
                    _buildUserStatCard(
                      width: cardWidth,
                      title: 'إجمالي المستخدمين',
                      count: _users.length,
                      subtitle: suspendedUsers.isNotEmpty
                          ? 'موقوف: ${suspendedUsers.length}'
                          : 'جميع الحسابات المسجلة',
                      icon: Icons.people_alt_outlined,
                      color: const Color(0xFF1E3A8A),
                      selected: _userFilter == _UserFilter.all,
                      onTap: () =>
                          setState(() => _userFilter = _UserFilter.all),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // ===== SEARCH & FILTER BAR =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _userSearchCtrl,
                      decoration: InputDecoration(
                        hintText: 'ابحث بالاسم أو البريد الإلكتروني أو الباقة...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _userSearchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: () {
                                  _userSearchCtrl.clear();
                                  setState(() => _userSearchQuery = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _userSearchQuery = v),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('الكل (${_users.length})'),
                          selected: _userFilter == _UserFilter.all,
                          onSelected: (_) =>
                              setState(() => _userFilter = _UserFilter.all),
                        ),
                        ChoiceChip(
                          avatar: Icon(
                            Icons.workspace_premium_rounded,
                            size: 16,
                            color: Colors.green.shade700,
                          ),
                          label: Text(
                            'اشتروا التطبيق (${purchasedUsers.length})',
                          ),
                          selected: _userFilter == _UserFilter.purchased,
                          onSelected: (_) => setState(
                            () => _userFilter = _UserFilter.purchased,
                          ),
                        ),
                        ChoiceChip(
                          avatar: Icon(
                            Icons.hourglass_top_rounded,
                            size: 16,
                            color: Colors.blue.shade700,
                          ),
                          label: Text(
                            'في مرحلة التجربة (${trialUsers.length})',
                          ),
                          selected: _userFilter == _UserFilter.trial,
                          onSelected: (_) =>
                              setState(() => _userFilter = _UserFilter.trial),
                        ),
                        ChoiceChip(
                          avatar: Icon(
                            Icons.timer_off_outlined,
                            size: 16,
                            color: Colors.orange.shade800,
                          ),
                          label: Text('منتهي (${expiredUsers.length})'),
                          selected: _userFilter == _UserFilter.expired,
                          onSelected: (_) => setState(
                            () => _userFilter = _UserFilter.expired,
                          ),
                        ),
                        if (suspendedUsers.isNotEmpty)
                          ChoiceChip(
                            avatar: Icon(
                              Icons.block_rounded,
                              size: 16,
                              color: Colors.red.shade700,
                            ),
                            label: Text('موقوف (${suspendedUsers.length})'),
                            selected: _userFilter == _UserFilter.suspended,
                            onSelected: (_) => setState(
                              () => _userFilter = _UserFilter.suspended,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (filteredUsers.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(
                        Icons.person_search_rounded,
                        size: 44,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'لا يوجد مستخدمون مطابقون لخيارات البحث أو التصفية الحالية.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final u in filteredUsers) _buildUserDetailCard(u),
          ],
        ),
      ),
    );
  }

  Widget _buildUserStatCard({
    required double width,
    required String title,
    required int count,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? color : Colors.grey.shade200,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const Spacer(),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserDetailCard(UserLicenseInfo u) {
    final redeemedKey = _findRedeemedKeyForUser(u);
    final effectiveCode = (u.licenseCode != null && u.licenseCode!.isNotEmpty)
        ? u.licenseCode
        : redeemedKey?.code;
    final effectivePurchaseDate = u.purchasedAt ?? redeemedKey?.usedAt;

    final (badgeText, badgeColor, statusIcon) = switch (u.state) {
      LicenseState.activeSubscription => (
          u.isLifetime
              ? 'اشترى التطبيق • ترخيص دائم'
              : 'اشترى التطبيق • متبقي ${u.daysRemaining} يوم',
          Colors.green.shade700,
          Icons.workspace_premium_rounded,
        ),
      LicenseState.activeTrial => (
          'مرحلة التجربة • متبقي ${u.daysRemaining} يوم',
          Colors.blue.shade700,
          Icons.hourglass_top_rounded,
        ),
      LicenseState.expired => (
          'انتهت الفترة التجريبية / الاشتراك',
          Colors.orange.shade800,
          Icons.timer_off_outlined,
        ),
      LicenseState.suspended => (
          'حساب موقوف',
          Colors.red.shade700,
          Icons.block_rounded,
        ),
      _ => ('غير محدد', Colors.grey, Icons.help_outline),
    };

    double? trialProgress;
    if (u.isInTrial) {
      const totalDays = LicenseService.trialDurationDays;
      final elapsed = (totalDays - u.daysRemaining).clamp(0, totalDays);
      trialProgress = elapsed / totalDays;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: badgeColor.withValues(alpha: 0.12),
                  child: Icon(
                    u.isAdmin ? Icons.admin_panel_settings : statusIcon,
                    color: badgeColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            u.displayName.isNotEmpty ? u.displayName : u.email,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          if (u.isAdmin)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.purple.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'مدير',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.purple.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        u.email,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      if (u.phone.isNotEmpty ||
                          u.jobTitle.isNotEmpty ||
                          u.institution.isNotEmpty ||
                          u.country.isNotEmpty ||
                          u.interfaceLanguage.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            if (u.phone.isNotEmpty)
                              Text(
                                'الهاتف: ${u.phone}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            if (u.jobTitle.isNotEmpty)
                              Text(
                                'المسمى: ${u.jobTitle}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            if (u.institution.isNotEmpty)
                              Text(
                                'المؤسسة: ${u.institution}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            if (u.country.isNotEmpty)
                              Text(
                                'الدولة: ${u.country}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            if (u.interfaceLanguage.isNotEmpty)
                              Text(
                                'الواجهة: ${u.interfaceLanguage}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 15, color: badgeColor),
                            const SizedBox(width: 6),
                            Text(
                              badgeText,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'إدارة الصلاحية',
                  onSelected: (action) {
                    if (action == '7') _updateUser(u, days: 7);
                    if (action == '30') _updateUser(u, days: 30);
                    if (action == '365') _updateUser(u, days: 365);
                    if (action == 'life') _updateUser(u, lifetime: true);
                    if (action == 'suspend') _updateUser(u, suspend: true);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: '7',
                      child: Text('تمديد أسبوع (7 أيام)'),
                    ),
                    PopupMenuItem(
                      value: '30',
                      child: Text('تفعيل شهر (30 يوم)'),
                    ),
                    PopupMenuItem(
                      value: '365',
                      child: Text('تفعيل سنة (365 يوم)'),
                    ),
                    PopupMenuItem(
                      value: 'life',
                      child: Text('ترخيص دائم (مدى الحياة)'),
                    ),
                    PopupMenuItem(
                      value: 'suspend',
                      child: Text(
                        'إيقاف الحساب',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (trialProgress != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'تقدم فترة التجربة (${LicenseService.trialDurationDays - u.daysRemaining} من ${LicenseService.trialDurationDays} أيام)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.blue.shade800,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'متبقي ${u.daysRemaining} يوم',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: trialProgress,
                  minHeight: 6,
                  backgroundColor: Colors.blue.shade50,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Colors.blue.shade600,
                  ),
                ),
              ),
            ],
            const Divider(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _buildUserMetaPill(
                  icon: Icons.card_membership_outlined,
                  label: 'الباقة',
                  value: u.planName.isNotEmpty
                      ? u.planName
                      : (u.isPurchased
                          ? (u.isLifetime ? 'ترخيص دائم' : 'اشتراك مفعّل')
                          : 'تجربة مجانية (${LicenseService.trialDurationDays} أيام)'),
                ),
                _buildUserMetaPill(
                  icon: Icons.calendar_today_outlined,
                  label: 'تاريخ التسجيل',
                  value: _formatShortDate(u.createdAt ?? u.trialStartsAt),
                ),
                if (u.isPurchased) ...[
                  if (effectivePurchaseDate != null)
                    _buildUserMetaPill(
                      icon: Icons.shopping_bag_outlined,
                      label: 'تاريخ الشراء',
                      value: _formatShortDate(effectivePurchaseDate),
                      highlightColor: Colors.green.shade700,
                    ),
                  _buildUserMetaPill(
                    icon: Icons.event_available_outlined,
                    label: 'انتهاء الاشتراك',
                    value: u.isLifetime
                        ? 'مدى الحياة'
                        : _formatShortDate(u.subscriptionEndsAt),
                    highlightColor: Colors.green.shade700,
                  ),
                  if (effectiveCode != null && effectiveCode.isNotEmpty)
                    _buildUserMetaPill(
                      icon: Icons.vpn_key_outlined,
                      label: 'كود التفعيل',
                      value: effectiveCode,
                      highlightColor: Colors.green.shade800,
                    ),
                ],
                if (u.isInTrial) ...[
                  _buildUserMetaPill(
                    icon: Icons.play_circle_outline,
                    label: 'بداية التجربة',
                    value: _formatShortDate(u.trialStartsAt),
                    highlightColor: Colors.blue.shade700,
                  ),
                  _buildUserMetaPill(
                    icon: Icons.event_outlined,
                    label: 'نهاية التجربة',
                    value: _formatShortDate(u.trialEndsAt),
                    highlightColor: Colors.blue.shade700,
                  ),
                ],
                if (u.isExpired) ...[
                  _buildUserMetaPill(
                    icon: Icons.event_busy_outlined,
                    label: u.subscriptionEndsAt != null
                        ? 'انتهى الاشتراك في'
                        : 'انتهت التجربة في',
                    value: _formatShortDate(
                      u.subscriptionEndsAt ?? u.trialEndsAt,
                    ),
                    highlightColor: Colors.orange.shade800,
                  ),
                ],
                if (u.lastSeenAt != null)
                  _buildUserMetaPill(
                    icon: Icons.access_time_rounded,
                    label: 'آخر نشاط',
                    value: _formatDate(u.lastSeenAt),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserMetaPill({
    required IconData icon,
    required String label,
    required String value,
    Color? highlightColor,
  }) {
    final color = highlightColor ?? Colors.grey.shade700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeysTab() {
    if (_licenseError != null) {
      return _buildPermissionErrorCard(_licenseError!);
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إنشاء كود تفعيل جديد (يُستخدم مرة واحدة)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _generateKey(7, 'تمديد أسبوع'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('أسبوع (7 أيام)'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _generateKey(30, 'اشتراك شهري'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('شهر (30 يوم)'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _generateKey(365, 'اشتراك سنوي'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('سنة (365 يوم)'),
                        ),
                        FilledButton.icon(
                          onPressed: () =>
                              _generateKey(0, 'ترخيص دائم (مدى الحياة)'),
                          icon: const Icon(Icons.workspace_premium, size: 18),
                          label: const Text('مدى الحياة'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (final k in _keys)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    k.active
                        ? Icons.vpn_key_rounded
                        : Icons.check_circle_outline,
                    color: k.active ? Colors.green.shade700 : Colors.grey,
                  ),
                  title: SelectableText(
                    k.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  subtitle: Text(
                    k.active
                        ? '${k.planLabel} • جاهز للاستخدام'
                        : '${k.planLabel} • مستخدم بواسطة: ${k.usedByEmail ?? '-'}',
                  ),
                  trailing: k.active
                      ? IconButton(
                          tooltip: 'نسخ الكود',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: k.code));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('تم نسخ ${k.code}')),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded),
                        )
                      : const Chip(label: Text('مُستخدم')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAndroidApkUrlDialog() async {
    final urlCtrl = TextEditingController(text: _media.androidApkUrl);
    final versionCtrl = TextEditingController(text: _media.androidApkVersion);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.android_rounded, color: Color(0xFF16A34A)),
            SizedBox(width: 8),
            Expanded(child: Text('رابط تحميل تطبيق الأندرويد (APK)')),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'رابط تحميل ملف APK المباشر',
                  hintText: 'https://...SmartExamGrader.apk',
                  prefixIcon: Icon(Icons.link_rounded),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: versionCtrl,
                decoration: const InputDecoration(
                  labelText: 'رقم الإصدار (اختياري)',
                  hintText: '1.0.0',
                  prefixIcon: Icon(Icons.tag_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'يمكنك وضع رابط مباشر من Firebase أو GitHub Releases أو Google Drive أو MediaFire. سيظهر هذا الرابط تلقائياً في صفحة تحميل الأندرويد.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حفظ الرابط'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final cleanUrl = urlCtrl.text.trim();
      final cleanVer =
          versionCtrl.text.trim().isEmpty ? '1.0.0' : versionCtrl.text.trim();
      await _persistMedia(
        _media.copyWith(
          androidApkUrl: cleanUrl,
          androidApkVersion: cleanVer,
        ),
        successMessage: cleanUrl.isEmpty
            ? 'تم مسح رابط تحميل الأندرويد.'
            : 'تم حفظ رابط تحميل الأندرويد بنجاح.',
      );
    }
    urlCtrl.dispose();
    versionCtrl.dispose();
  }

  Widget _buildMediaTab() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ===== ANDROID APK DOWNLOAD LINK SECTION =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.android_rounded,
                                color: Color(0xFF16A34A)),
                            const SizedBox(width: 8),
                            const Text(
                              'رابط تحميل تطبيق الأندرويد (APK)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              label: Text('v${_media.androidApkVersion}'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        FilledButton.icon(
                          onPressed:
                              _savingMedia ? null : _showAndroidApkUrlDialog,
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('تعديل رابط APK'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Text(
                        _media.androidApkUrl.trim().isNotEmpty
                            ? _media.androidApkUrl.trim()
                            : 'لم يتم تعيين رابط تحميل APK بعد. اضغط «تعديل رابط APK» لإضافة الرابط الذي سيظهر في صفحة تحميل الأندرويد.',
                        style: TextStyle(
                          fontSize: 13,
                          color: _media.androidApkUrl.trim().isNotEmpty
                              ? const Color(0xFF0F172A)
                              : Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ===== IMAGES SECTION =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_library_outlined,
                                color: Color(0xFF1D4ED8)),
                            SizedBox(width: 8),
                            Text(
                              'صور وشرائح الصفحة الرئيسية',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _savingMedia ? null : _resetMediaDefaults,
                              icon: const Icon(Icons.restore_rounded, size: 18),
                              label: const Text('استعادة الافتراضي'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: _savingMedia
                                  ? null
                                  : () => _showImageSlideDialog(),
                              icon: const Icon(Icons.add_photo_alternate_outlined,
                                  size: 18),
                              label: const Text('إضافة صورة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (int i = 0; i < _media.images.length; i++)
                      _buildImageAdminTile(_media.images[i], i),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ===== VIDEOS SECTION =====
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.ondemand_video_rounded,
                                color: Color(0xFF0D9488)),
                            SizedBox(width: 8),
                            Text(
                              'فيديوهات الصفحة الرئيسية',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        FilledButton.icon(
                          onPressed:
                              _savingMedia ? null : () => _showVideoDialog(),
                          icon: const Icon(Icons.video_call_outlined, size: 18),
                          label: const Text('إضافة فيديو'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (int i = 0; i < _media.videos.length; i++)
                      _buildVideoAdminTile(_media.videos[i], i),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageAdminTile(LandingImageSlide slide, int index) {
    final preview = LandingMediaService.buildImageFromSource(
      slide.imageUrl,
      fit: BoxFit.cover,
      width: 64,
      height: 64,
    );
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.grey.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: preview ??
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(slide.colorStart), Color(slide.colorEnd)],
                  ),
                ),
                child: const Icon(Icons.image_outlined, color: Colors.white),
              ),
        ),
        title: Text(
          '${slide.stepBadge} • ${slide.title}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          slide.description,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5),
        ),
        trailing: Wrap(
          spacing: 2,
          children: [
            IconButton(
              tooltip: 'نقل للأعلى',
              onPressed: index > 0 ? () => _moveImageSlide(index, -1) : null,
              icon: const Icon(Icons.arrow_upward_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'نقل للأسفل',
              onPressed: index < _media.images.length - 1
                  ? () => _moveImageSlide(index, 1)
                  : null,
              icon: const Icon(Icons.arrow_downward_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'تعديل',
              onPressed: () =>
                  _showImageSlideDialog(existing: slide, index: index),
              icon: const Icon(Icons.edit_outlined, color: Color(0xFF1D4ED8)),
            ),
            IconButton(
              tooltip: 'حذف',
              onPressed: () => _deleteImageSlide(index),
              icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoAdminTile(LandingVideoItem video, int index) {
    final thumb = LandingMediaService.buildImageFromSource(
      video.effectiveThumbnailUrl,
      fit: BoxFit.cover,
      width: 72,
      height: 54,
    );
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.grey.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: thumb ??
              Container(
                width: 72,
                height: 54,
                color: const Color(0xFF1E3A8A),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
              ),
        ),
        title: Text(
          video.title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          video.videoUrl.isNotEmpty
              ? video.videoUrl
              : (video.description.isNotEmpty
                  ? video.description
                  : 'بدون رابط فيديو بعد'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5),
        ),
        trailing: Wrap(
          spacing: 2,
          children: [
            IconButton(
              tooltip: 'تعديل',
              onPressed: () => _showVideoDialog(existing: video, index: index),
              icon: const Icon(Icons.edit_outlined, color: Color(0xFF1D4ED8)),
            ),
            IconButton(
              tooltip: 'حذف',
              onPressed: () => _deleteVideo(index),
              icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminPreviewShell extends StatelessWidget {
  final String pageLabel;
  final Widget child;

  const _AdminPreviewShell({
    required this.pageLabel,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    return Column(
      children: [
        Material(
          color: const Color(0xFF0F172A),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFF38BDF8),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        'وضع مراجعة المدير — $pageLabel',
                        'Admin Review Mode — $pageLabel',
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: Text(
                      tr('العودة للوحة التحكم', 'Back to Admin'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _AdminPortalTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AdminPortalTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        trailing: const Icon(Icons.open_in_new_rounded, size: 18),
      ),
    );
  }
}
