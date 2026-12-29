import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/admin_analytics_service.dart';
import '../services/export_platform.dart';
import '../services/landing_media_service.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../widgets/inline_video_player.dart';
import '../widgets/language_switcher_button.dart';
import '../widgets/pricing_plans_widget.dart';
import 'android_download_screen.dart';
import 'auth_screen.dart';

class LandingScreen extends StatefulWidget {
  final VoidCallback onEnterApp;

  const LandingScreen({super.key, required this.onEnterApp});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  // ===== Easy-to-edit Contact & Demo Media Settings =====
  static const String brandName = 'N.Z.remark';
  static const String appTitle = 'مصحح الاختبارات الذكي';
  static const String contactWhatsApp = '+964 7XX XXX XXXX';
  static const String contactPhone = '009647711059175';
  // App support email (kept hidden from UI; used internally when sending emails)
  static const String contactEmail = 'support@nzremark.com';
  // ======================================================

  final _scrollController = ScrollController();
  final _showcaseKey = GlobalKey();
  final _contactKey = GlobalKey();
  final _pageController = PageController();

  int _mediaTab = 0; // 0 = صور, 1 = فيديو
  int _currentSlide = 0;
  int _currentVideoIndex = 0;
  LandingMediaConfig _media = LandingMediaService.instance.notifier.value;

  static const _fallbackIcons = [
    Icons.edit_note_rounded,
    Icons.print_rounded,
    Icons.document_scanner_rounded,
    Icons.bar_chart_rounded,
    Icons.auto_awesome_rounded,
  ];

  @override
  void initState() {
    super.initState();
    LandingMediaService.instance.notifier.addListener(_onMediaUpdated);
    LandingMediaService.instance.loadMedia();
  }

  void _onMediaUpdated() {
    if (!mounted) return;
    final next = LandingMediaService.instance.notifier.value;
    setState(() {
      _media = next;
      if (_currentSlide >= _media.images.length) {
        _currentSlide = 0;
      }
      if (_currentVideoIndex >= _media.videos.length) {
        _currentVideoIndex = 0;
      }
    });
  }

  @override
  void dispose() {
    LandingMediaService.instance.notifier.removeListener(_onMediaUpdated);
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
    );
  }

  void _copyContact(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('تم نسخ $label: $value', 'Copied $label: $value'),
        ),
      ),
    );
  }

  Future<void> _showEmailComposeDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final subjectCtrl = TextEditingController(
      text: tr('استفسار بخصوص $brandName', 'Inquiry about $brandName'),
    );
    final messageCtrl = TextEditingController();
    bool sending = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.email_outlined, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('إرسال رسالة بريد إلكتروني', 'Send Email Message'),
                  style: const TextStyle(
                    fontSize: 18,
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
                  children: [
                    Text(
                      tr(
                        'أدخل بياناتك ورسالتك وسيتم إرسالها مباشرة إلى فريق $brandName.',
                        'Enter your details and message to send directly to the $brandName team.',
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: tr('اسم المرسل', 'Your Name'),
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? tr('يرجى إدخال اسم المرسل', 'Please enter your name')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tr('البريد الإلكتروني للمرسل', 'Your Email'),
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                      ),
                      validator: (v) => (v == null ||
                              !v.trim().contains('@') ||
                              !v.trim().contains('.'))
                          ? tr(
                              'يرجى إدخال بريد إلكتروني صحيح',
                              'Please enter a valid email address',
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: subjectCtrl,
                      decoration: InputDecoration(
                        labelText: tr('موضوع الرسالة', 'Subject'),
                        prefixIcon: const Icon(Icons.subject_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: messageCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: tr('نص الرسالة', 'Message'),
                        alignLabelWithHint: true,
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(bottom: 56),
                          child: Icon(Icons.message_outlined),
                        ),
                      ),
                      validator: (v) => (v == null || v.trim().length < 5)
                          ? tr(
                              'يرجى كتابة نص الرسالة',
                              'Please write your message',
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
              onPressed: sending ? null : () => Navigator.pop(ctx),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: sending
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => sending = true);
                      final senderName = nameCtrl.text.trim();
                      final senderEmail = emailCtrl.text.trim();
                      final subject = subjectCtrl.text.trim().isEmpty
                          ? tr(
                              'رسالة من $senderName عبر $brandName',
                              'Message from $senderName via $brandName',
                            )
                          : subjectCtrl.text.trim();
                      final message = messageCtrl.text.trim();
                      final fullBody =
                          'Sender: $senderName\n'
                          'Email: $senderEmail\n\n'
                          'Message:\n$message';

                      try {
                        AdminAnalyticsService.instance.logActivity(
                          action: 'رسالة بريد إلكتروني من الموقع',
                          details:
                              'المرسل: $senderName ($senderEmail) | الموضوع: $subject | الرسالة: $message',
                          actorEmailOverride: senderEmail,
                        );

                        await shareOrEmailStudent(
                          to: contactEmail,
                          subject: subject,
                          body: fullBody,
                        );

                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'تم تجهيز وإرسال رسالتك بنجاح.',
                                'Your message has been prepared and sent.',
                              ),
                            ),
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => sending = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'تعذر فتح تطبيق البريد الإلكتروني: $e',
                                'Could not open email app: $e',
                              ),
                            ),
                          ),
                        );
                      }
                    },
              icon: sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(tr('إرسال', 'Send')),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    emailCtrl.dispose();
    subjectCtrl.dispose();
    messageCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 860;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          // ==================== STICKY NAVIGATION BAR ====================
          SliverAppBar(
            pinned: true,
            elevation: 0,
            backgroundColor: Colors.white.withValues(alpha: 0.96),
            surfaceTintColor: Colors.white,
            toolbarHeight: isWide ? 70 : 62,
            titleSpacing: isWide ? 16 : 8,
            title: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(isWide ? 12 : 9),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: isWide ? 42 : 34,
                        height: isWide ? 42 : 34,
                        fit: BoxFit.cover,
                      ),
                    ),
                    SizedBox(width: isWide ? 12 : 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            brandName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isWide ? 17 : 14.5,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            tr(appTitle, 'Smart Exam Grader'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isWide ? 11.5 : 10,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isWide) ...[
                      TextButton(
                        onPressed: () => _scrollTo(_showcaseKey),
                        child: Text(tr('العرض التوضيحي', 'Demo')),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: () => showPricingPlansSheet(
                          context,
                          showFreeTrialPlan: true,
                          onSelectFreeTrial: widget.onEnterApp,
                        ),
                        icon: const Icon(Icons.sell_outlined, size: 17),
                        label: Text(tr('الأسعار', 'Pricing')),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: () => _scrollTo(_contactKey),
                        child: Text(tr('تواصل معنا', 'Contact Us')),
                      ),
                      const SizedBox(width: 10),
                    ] else ...[
                      IconButton(
                        tooltip: tr('الباقات والأسعار', 'Pricing & Plans'),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        onPressed: () => showPricingPlansSheet(
                          context,
                          showFreeTrialPlan: true,
                          onSelectFreeTrial: widget.onEnterApp,
                        ),
                        icon: const Icon(
                          Icons.sell_outlined,
                          size: 20,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                    LanguageSwitcherButton(compact: !isWide),
                    SizedBox(width: isWide ? 10 : 6),
                    FilledButton.icon(
                      onPressed: widget.onEnterApp,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4ED8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.symmetric(
                          horizontal: isWide ? 18 : 10,
                          vertical: isWide ? 12 : 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: Icon(
                        Icons.login_rounded,
                        size: isWide ? 18 : 15,
                      ),
                      label: Text(
                        isWide
                            ? tr('دخول التطبيق', 'Launch App')
                            : tr('دخول', 'Enter'),
                        style: TextStyle(fontSize: isWide ? 14 : 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ==================== PAGE CONTENT ====================
          SliverToBoxAdapter(
            child: Column(
              children: [
                _buildHeroSection(isWide),
                _buildPlatformsSection(isWide),
                _buildMediaShowcaseSection(isWide),
                _buildFeaturesSection(isWide),
                _buildContactSection(isWide),
                _buildFooter(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 1. HERO SECTION ====================
  Widget _buildHeroSection(bool isWide) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF0B1F4B),
            Color(0xFF1D4ED8),
            Color(0xFF0D9488),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1160),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: isWide ? 64 : 40,
            ),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 6, child: _buildHeroText(isWide)),
                      const SizedBox(width: 48),
                      Expanded(flex: 4, child: _buildHeroLogoVisual()),
                    ],
                  )
                : Column(
                    children: [
                      _buildHeroLogoVisual(),
                      const SizedBox(height: 28),
                      _buildHeroText(isWide),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroText(bool isWide) {
    return Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_awesome, color: Color(0xFF5EEAD4), size: 16),
              const SizedBox(width: 8),
              Text(
                tr(
                  'نظام التصحيح الإلكتروني الذكي (OMR)',
                  'Smart Optical Mark Recognition (OMR) System',
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          tr(
            'صحّح أوراق الامتحانات\nبسرعة فائقة ودقة متناهية',
            'Grade Exam Sheets\nFast & With Pinpoint Accuracy',
          ),
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: isWide ? 40 : 28,
            height: 1.25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          tr(
            'منصة $brandName المتكاملة للمدارس والمعاهد والجامعات: أنشئ الاختبار، اطبع أوراق التظليل، وصحّحها عبر كاميرا الهاتف أو الماسح الضوئي أو ملفات PDF مع استخراج تقارير Excel فوراً.',
            'The all-in-one $brandName platform for schools, institutes, and universities: create exams, print bubble sheets, and grade via phone camera, desktop scanner, or PDF with instant Excel reports.',
          ),
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.90),
            fontSize: isWide ? 16 : 14.5,
            height: 1.65,
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 14,
          runSpacing: 12,
          alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: widget.onEnterApp,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.rocket_launch_rounded),
              label: Text(
                tr(
                  'ابدأ الآن (تجربة مجانية 7 أيام)',
                  'Start Now (7-Day Free Trial)',
                ),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _scrollTo(_showcaseKey),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: Text(
                tr('شاهد العرض التوضيحي', 'Watch Demo'),
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHeroLogoVisual() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(36),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.25),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 32,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                'assets/images/app_logo.png',
                width: 190,
                height: 190,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                tr(
                  'دقة عالية • سرعة فائقة • سهولة تامة',
                  'High Accuracy • Ultra Fast • Effortless',
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 2. PLATFORMS COMPATIBILITY SECTION ====================
  Widget _buildPlatformsSection(bool isWide) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 16),
          child: Column(
            children: [
              Text(
                tr(
                  'يعمل بسلاسة على جميع أجهزتك',
                  'Works Seamlessly Across All Your Devices',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'توافق كامل مع أنظمة الحاسوب والهواتف الذكية والمتصفح لتجربة استخدام مرنة في أي مكان',
                  'Full compatibility with desktop, mobile, and web browsers for a flexible workflow anywhere',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(
                builder: (context, constraints) {
                  final maxW = constraints.maxWidth;
                  final cols = maxW >= 820
                      ? 4
                      : maxW >= 500
                          ? 2
                          : 1;
                  final tileW = (maxW - (14 * (cols - 1))) / cols;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      SizedBox(
                        width: tileW,
                        child: _PlatformBadgeCard(
                          title: 'Windows',
                          subtitle: tr(
                            'أجهزة الحاسوب والماسح الضوئي (ADF)',
                            'Desktop PC & ADF Document Scanners',
                          ),
                          accentColor: const Color(0xFF0078D4),
                          customIcon: const _WindowsLogoIcon(
                            color: Color(0xFF0078D4),
                            size: 30,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _PlatformBadgeCard(
                          title: 'Android',
                          subtitle: tr(
                            'تصحيح فوري بكاميرا هواتف أندرويد',
                            'Instant camera grading on Android phones',
                          ),
                          accentColor: const Color(0xFF16A34A),
                          icon: Icons.android_rounded,
                          actionLabel: tr(
                            'تحميل تطبيق الأندرويد',
                            'Download Android APK',
                          ),
                          onTap: _handleAndroidCardTap,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _PlatformBadgeCard(
                          title: 'iOS',
                          subtitle: tr(
                            'متوافق مع أجهزة iPhone و iPad',
                            'Compatible with iPhone & iPad devices',
                          ),
                          accentColor: const Color(0xFF0F172A),
                          icon: Icons.phone_iphone_rounded,
                          actionLabel: tr(
                            'طريقة التثبيت على الآيفون',
                            'Install on iPhone',
                          ),
                          onTap: _handleIosCardTap,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _PlatformBadgeCard(
                          title: 'Web / PWA',
                          subtitle: tr(
                            'تثبيت كأيقونة والعمل عبر المتصفح',
                            'Install as an app & work right in your browser',
                          ),
                          accentColor: const Color(0xFF0D9488),
                          icon: Icons.language_rounded,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleAndroidCardTap() {
    if (!LicenseService.instance.isFirebaseReady ||
        LicenseService.instance.currentUser != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AndroidDownloadScreen(
            onEnterApp: widget.onEnterApp,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (authContext) => AuthScreen(
          onAuthenticated: (_) {
            Navigator.of(authContext).pushReplacement(
              MaterialPageRoute(
                builder: (_) => AndroidDownloadScreen(
                  onEnterApp: widget.onEnterApp,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _handleIosCardTap() {
    if (!LicenseService.instance.isFirebaseReady ||
        LicenseService.instance.currentUser != null) {
      _showIosInstallGuideDialog();
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (authContext) => AuthScreen(
          onAuthenticated: (_) {
            Navigator.of(authContext).pop();
            if (!mounted) return;
            _showIosInstallGuideDialog();
          },
        ),
      ),
    );
  }

  void _showIosInstallGuideDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.phone_iphone_rounded,
                          color: Color(0xFF0F172A),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                'تثبيت التطبيق على الآيفون والآيباد',
                                'Install on iPhone & iPad',
                              ),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr(
                                'تثبيت مباشر بدون App Store خلال ثوانٍ',
                                'Direct install without App Store in seconds',
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                        tooltip: tr('إغلاق', 'Close'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _buildIosInstallStep(
                    stepNumber: '1',
                    icon: Icons.explore_outlined,
                    title: tr(
                      'افتح الموقع عبر متصفح Safari',
                      'Open this site in Safari',
                    ),
                    description: tr(
                      'تأكد من فتح رابط الموقع في متصفح Safari الرسمي على جهاز الآيفون أو الآيباد.',
                      'Make sure you open the website in Apple Safari on your iPhone or iPad.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildIosInstallStep(
                    stepNumber: '2',
                    icon: Icons.ios_share_rounded,
                    title: tr(
                      'اضغط على زر المشاركة (Share)',
                      'Tap the Share button',
                    ),
                    description: tr(
                      'اضغط على أيقونة المشاركة (مربع يخرج منه سهم للأعلى) في أسفل شاشة Safari.',
                      'Tap the Share icon (square with an upward arrow) at the bottom of Safari.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildIosInstallStep(
                    stepNumber: '3',
                    icon: Icons.add_box_outlined,
                    title: tr(
                      'اختر «إضافة إلى الشاشة الرئيسية»',
                      'Select "Add to Home Screen"',
                    ),
                    description: tr(
                      'مرّر القائمة واختر «إضافة إلى الشاشة الرئيسية» ثم اضغط «إضافة» في الأعلى.',
                      'Scroll down, tap "Add to Home Screen", then tap "Add" in the top corner.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D4ED8).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF1D4ED8).withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.camera_alt_outlined,
                          color: Color(0xFF1D4ED8),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr(
                              'سيظهر التطبيق بأيقونته على شاشتك الرئيسية ويعمل بملء الشاشة، ويمكنك تصوير أوراق الامتحانات مباشرة بالكاميرا أو رفع الصور وملفات PDF.',
                              'The app will appear on your Home Screen and run full-screen. You can capture exam sheets directly with your camera or upload images & PDFs.',
                            ),
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      tr('حسناً، فهمت', 'Got it'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildIosInstallStep({
    required String stepNumber,
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              stepNumber,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: const Color(0xFF1D4ED8)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 3. MEDIA SHOWCASE (IMAGES & VIDEO) ====================
  Widget _buildMediaShowcaseSection(bool isWide) {
    return Container(
      key: _showcaseKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            children: [
              Text(
                tr(
                  'عرض توضيحي لطريقة عمل البرنامج',
                  'How the Platform Works',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'استعرض خطوات التصحيح الذكي بالصور أو شاهد العرض التوضيحي المرئي',
                  'Explore the smart grading workflow in slides or watch the promo video',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
              const SizedBox(height: 20),

              // Toggle between Images Gallery & Video Showcase
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(tr('معرض الصور التوضيحية', 'Image Gallery')),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: const Icon(Icons.ondemand_video_rounded),
                    label: Text(tr('الفيديو التعريفي', 'Intro Video')),
                  ),
                ],
                selected: {_mediaTab},
                onSelectionChanged: (set) =>
                    setState(() => _mediaTab = set.first),
              ),
              const SizedBox(height: 22),

              if (_mediaTab == 0)
                _buildImageCarousel(isWide)
              else
                _buildVideoShowcase(isWide),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageCarousel(bool isWide) {
    final slides = _media.images.isNotEmpty
        ? _media.images
        : LandingMediaService.defaultConfig.images;
    final safeIndex = _currentSlide.clamp(0, slides.length - 1);

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          SizedBox(
            height: isWide ? 350 : 540,
            child: PageView.builder(
              controller: _pageController,
              itemCount: slides.length,
              onPageChanged: (i) => setState(() => _currentSlide = i),
              itemBuilder: (context, index) {
                final slide = slides[index];
                return Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(slide.colorStart), Color(slide.colorEnd)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  padding: EdgeInsets.all(isWide ? 36 : 20),
                  child: isWide
                      ? Row(
                          children: [
                            Expanded(
                              flex: 6,
                              child: _buildSlideText(slide, isWide),
                            ),
                            const SizedBox(width: 32),
                            Expanded(
                              flex: 4,
                              child: _buildSlideGraphic(slide, index: index),
                            ),
                          ],
                        )
                      : Center(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildSlideGraphic(
                                  slide,
                                  index: index,
                                  compact: true,
                                ),
                                const SizedBox(height: 14),
                                _buildSlideText(slide, isWide),
                              ],
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton.filledTonal(
                  tooltip: tr('السابق', 'Previous'),
                  onPressed: safeIndex > 0
                      ? () => _pageController.previousPage(
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOut,
                          )
                      : null,
                  icon: Icon(
                    LocaleService.instance.isEnglish
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                  ),
                ),
                Row(
                  children: List.generate(slides.length, (i) {
                    final active = i == safeIndex;
                    return GestureDetector(
                      onTap: () => _pageController.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOut,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 28 : 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF1D4ED8)
                              : Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                  }),
                ),
                IconButton.filledTonal(
                  tooltip: tr('التالي', 'Next'),
                  onPressed: safeIndex < slides.length - 1
                      ? () => _pageController.nextPage(
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOut,
                          )
                      : null,
                  icon: Icon(
                    LocaleService.instance.isEnglish
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlideText(LandingImageSlide rawSlide, bool isWide) {
    final slide = LandingMediaService.localizeSlide(rawSlide);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            slide.stepBadge,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          slide.title,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: isWide ? 24 : 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          slide.description,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.92),
            fontSize: 14,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            for (final h in slide.highlights)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  '✓ $h',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSlideGraphic(
    LandingImageSlide slide, {
    required int index,
    bool compact = false,
  }) {
    final customImage = LandingMediaService.buildImageFromSource(
      slide.imageUrl,
      fit: BoxFit.cover,
      width: compact ? 180 : 280,
      height: compact ? 120 : 220,
    );
    if (customImage != null) {
      return Center(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(compact ? 16 : 22),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(compact ? 14 : 20),
            child: customImage,
          ),
        ),
      );
    }

    return Center(
      child: Container(
        width: compact ? 84 : 190,
        height: compact ? 84 : 190,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(compact ? 20 : 36),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: Icon(
          _fallbackIcons[index % _fallbackIcons.length],
          color: Colors.white,
          size: compact ? 42 : 88,
        ),
      ),
    );
  }

  Widget _buildVideoShowcase(bool isWide) {
    final videos = _media.videos.isNotEmpty
        ? _media.videos
        : LandingMediaService.defaultConfig.videos;
    final safeIdx = _currentVideoIndex.clamp(0, videos.length - 1);
    final video = LandingMediaService.localizeVideo(videos[safeIdx]);
    final rawUrl = video.videoUrl.trim();
    final effectiveUrl =
        (rawUrl.isEmpty || rawUrl.contains('export-download.canva.com'))
            ? 'videos/promo.mp4'
            : rawUrl;

    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth.isFinite
                        ? constraints.maxWidth
                        : 920.0;
                    final h = (w * 9 / 16).clamp(220.0, 520.0);
                    return SizedBox(
                      width: w,
                      height: h,
                      child: InlineVideoPlayer(
                        key: ValueKey('video_${video.id}_$effectiveUrl'),
                        videoUrl: effectiveUrl,
                        title: video.title,
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              video.title,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (video.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                video.description,
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (effectiveUrl.startsWith('http://') ||
                          effectiveUrl.startsWith('https://')) ...[
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          onPressed: () => openExternalUrl(effectiveUrl),
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: Text(
                            tr('فتح بنافذة مستقلة', 'Open in New Window'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (videos.length > 1) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (int i = 0; i < videos.length; i++)
                ChoiceChip(
                  label: Text(
                    LandingMediaService.localizeVideo(videos[i]).title,
                  ),
                  selected: i == safeIdx,
                  avatar: const Icon(Icons.play_circle_outline, size: 18),
                  onSelected: (_) {
                    setState(() {
                      _currentVideoIndex = i;
                    });
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ==================== 4. KEY FEATURES ====================
  Widget _buildFeaturesSection(bool isWide) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final cols = maxW >= 820
                  ? 3
                  : maxW >= 560
                      ? 2
                      : 1;
              final tileW = (maxW - (14 * (cols - 1))) / cols;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: tileW,
                    child: _FeatureTile(
                      icon: Icons.verified_rounded,
                      color: const Color(0xFF1D4ED8),
                      title: tr('دقة تصحيح عالية', 'High Grading Accuracy'),
                      description: tr(
                        'يتعامل تلقائياً مع الظلال والإضاءة المختلفة وزوايا التصوير ويكشف التظليل المكرر.',
                        'Automatically handles shadows, lighting variations, camera angles, and detects multiple marks.',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: _FeatureTile(
                      icon: Icons.table_chart_outlined,
                      color: const Color(0xFF059669),
                      title: tr('تصدير Excel جاهز', 'Ready-to-Use Excel Export'),
                      description: tr(
                        'ملف .xlsx منسق بالكامل باللغة العربية مع اسم الطالب والدرجة والنسبة وحالة النجاح.',
                        'Cleanly formatted .xlsx reports with student names, scores, percentages, and pass/fail status.',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: _FeatureTile(
                      icon: Icons.security_rounded,
                      color: const Color(0xFF7C3AED),
                      title: tr(
                        'تجربة مجانية وحماية سحابية',
                        'Free Trial & Cloud Licensing',
                      ),
                      description: tr(
                        'جرّب البرنامج مجاناً لمدة 7 أيام مع إدارة سحابية مرنة للاشتراكات وأكواد التفعيل.',
                        'Try the full platform free for 7 days with flexible cloud subscription & license key management.',
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ==================== 5. CONTACT SECTION ====================
  Widget _buildContactSection(bool isWide) {
    return Container(
      key: _contactKey,
      width: double.infinity,
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            children: [
              Text(
                tr(
                  'تواصل معنا للاستفسار والشراء',
                  'Contact Us for Inquiries & Licensing',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'فريق $brandName جاهز لمساعدتك وتفعيل اشتراكك بسرعة وسهولة',
                  'The $brandName team is ready to assist you and activate your license quickly',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 28),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: [
                  _ContactCard(
                    icon: Icons.chat_rounded,
                    color: const Color(0xFF22C55E),
                    label: tr('واتساب (WhatsApp)', 'WhatsApp'),
                    value: contactWhatsApp,
                    onTap: () => _copyContact(
                      tr('رقم الواتساب', 'WhatsApp number'),
                      contactWhatsApp,
                    ),
                  ),
                  _ContactCard(
                    icon: Icons.phone_in_talk_rounded,
                    color: const Color(0xFF38BDF8),
                    label: tr('الاتصال المباشر', 'Direct Call'),
                    value: contactPhone,
                    onTap: () => _copyContact(
                      tr('رقم الهاتف', 'Phone number'),
                      contactPhone,
                    ),
                  ),
                  _ContactCard(
                    icon: Icons.email_outlined,
                    color: const Color(0xFFA78BFA),
                    label: tr('البريد الإلكتروني', 'Email'),
                    value: tr('اضغط لإرسال رسالة', 'Click to Send a Message'),
                    isLtrValue: LocaleService.instance.isEnglish,
                    trailingIcon: Icons.send_rounded,
                    onTap: _showEmailComposeDialog,
                  ),
                ],
              ),
              const SizedBox(height: 30),
              FilledButton.icon(
                onPressed: widget.onEnterApp,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 30,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.login_rounded),
                label: Text(
                  tr(
                    'الانتقال إلى صفحة التسجيل والدخول للبرنامج',
                    'Go to Registration & Launch App',
                  ),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== 6. FOOTER ====================
  Widget _buildFooter() {
    return Container(
      width: double.infinity,
      color: const Color(0xFF090F1E),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              'assets/images/app_logo.png',
              width: 24,
              height: 24,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          const Icon(Icons.copyright_rounded, color: Color(0xFFEAB308), size: 16),
          const SizedBox(width: 6),
          Text(
            tr(
              'جميع الحقوق محفوظة N.Z.remark',
              'All Rights Reserved © N.Z.remark',
            ),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformBadgeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accentColor;
  final IconData? icon;
  final Widget? customIcon;
  final VoidCallback? onTap;
  final String? actionLabel;

  const _PlatformBadgeCard({
    required this.title,
    required this.subtitle,
    required this.accentColor,
    this.icon,
    this.customIcon,
    this.onTap,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: customIcon ?? Icon(icon, color: accentColor, size: 32),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
          if (actionLabel != null && onTap != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded, size: 14, color: accentColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      actionLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: accentColor.withValues(alpha: onTap != null ? 0.35 : 0.22),
        ),
      ),
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(18),
              child: content,
            )
          : content,
    );
  }
}

class _WindowsLogoIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _WindowsLogoIcon({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    final paneSize = (size - 4) / 2;
    return SizedBox(
      width: size,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: paneSize,
                height: paneSize,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: paneSize,
                height: paneSize,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: paneSize,
                height: paneSize,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: paneSize,
                height: paneSize,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String description;

  const _FeatureTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool isLtrValue;
  final IconData trailingIcon;

  const _ContactCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
    this.isLtrValue = true,
    this.trailingIcon = Icons.copy_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    textDirection:
                        isLtrValue ? TextDirection.ltr : TextDirection.rtl,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              trailingIcon,
              color: Colors.white.withValues(alpha: 0.5),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
