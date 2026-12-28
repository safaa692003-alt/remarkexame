import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/export_platform.dart';
import '../services/landing_media_service.dart';
import '../services/locale_service.dart';
import '../widgets/language_switcher_button.dart';

class AndroidDownloadScreen extends StatefulWidget {
  final VoidCallback? onEnterApp;

  const AndroidDownloadScreen({super.key, this.onEnterApp});

  @override
  State<AndroidDownloadScreen> createState() => _AndroidDownloadScreenState();
}

class _AndroidDownloadScreenState extends State<AndroidDownloadScreen> {
  @override
  void initState() {
    super.initState();
    LandingMediaService.instance.loadMedia();
  }

  Future<void> _startDownload(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return;
    await openExternalUrl(clean);
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('تم نسخ رابط التحميل بنجاح', 'Download link copied'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1F4B),
        foregroundColor: Colors.white,
        title: Text(
          tr('تحميل تطبيق الأندرويد', 'Download Android App'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Center(child: LanguageSwitcherButton(compact: true)),
          ),
        ],
      ),
      body: ValueListenableBuilder<LandingMediaConfig>(
        valueListenable: LandingMediaService.instance.notifier,
        builder: (context, media, _) {
          final apkUrl = media.androidApkUrl.trim();
          final version = media.androidApkVersion.trim().isEmpty
              ? '1.0.0'
              : media.androidApkVersion.trim();
          final hasLink = apkUrl.isNotEmpty;

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hero Banner
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0B1F4B), Color(0xFF15803D)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF15803D)
                                .withValues(alpha: 0.22),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.android_rounded,
                              color: Colors.white,
                              size: 46,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            tr(
                              'مصحح الاختبارات الذكي — نسخة الأندرويد',
                              'Smart Exam Grader — Android App',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(
                              'تصحيح فوري لأوراق الامتحانات (OMR) بكاميرا هاتفك الأندرويد مع استخراج تقارير Excel و PDF.',
                              'Instant OMR exam grading with your Android phone camera, plus Excel & PDF reports.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.90),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              _HeroPill(
                                icon: Icons.verified_outlined,
                                label: tr('الإصدار $version', 'Version $version'),
                              ),
                              _HeroPill(
                                icon: Icons.camera_alt_outlined,
                                label: tr('تصحيح مباشر بالكاميرا', 'Live Camera Grading'),
                              ),
                              const _HeroPill(
                                icon: Icons.install_mobile_rounded,
                                label: 'APK',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Primary Download Card
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (hasLink) ...[
                              FilledButton.icon(
                                onPressed: () => _startDownload(apkUrl),
                                icon: const Icon(Icons.download_rounded, size: 22),
                                label: Text(
                                  tr(
                                    'تحميل تطبيق الأندرويد (SmartExamGrader.apk)',
                                    'Download Android App (SmartExamGrader.apk)',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                    horizontal: 20,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => _copyLink(apkUrl),
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: Text(
                                  tr('نسخ رابط التحميل', 'Copy Download Link'),
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline_rounded,
                                      color: Color(0xFFB45309),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        tr(
                                          'سيتم تفعيل رابط التحميل المباشر لملف APK قريباً من قِبل الإدارة. يمكنك حالياً الدخول والعمل مباشرة من المتصفح.',
                                          'The direct APK download link will be activated shortly by the admin. You can start using the web app right now.',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          height: 1.5,
                                          color: Color(0xFF78350F),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (widget.onEnterApp != null)
                                    FilledButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                        widget.onEnterApp!.call();
                                      },
                                      icon: const Icon(Icons.login_rounded),
                                      label: Text(
                                        tr(
                                          'الدخول إلى التطبيق عبر الويب',
                                          'Open Web App',
                                        ),
                                      ),
                                    ),
                                  OutlinedButton.icon(
                                    onPressed: () => Navigator.of(context).pop(),
                                    icon: const Icon(Icons.arrow_back_rounded),
                                    label: Text(
                                      tr('العودة للصفحة الرئيسية', 'Back to Home'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Installation Steps
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                'طريقة التثبيت على هاتف الأندرويد',
                                'How to Install on Android',
                              ),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 14),
                            _InstallStepTile(
                              number: '1',
                              icon: Icons.download_for_offline_outlined,
                              title: tr(
                                'تنزيل ملف التطبيق (APK)',
                                'Download the APK File',
                              ),
                              description: tr(
                                'اضغط على زر التحميل أعلاه وانتظر حتى يكتمل تنزيل ملف SmartExamGrader.apk.',
                                'Tap the download button above and wait for SmartExamGrader.apk to finish downloading.',
                              ),
                            ),
                            const SizedBox(height: 12),
                            _InstallStepTile(
                              number: '2',
                              icon: Icons.folder_open_rounded,
                              title: tr(
                                'فتح الملف من التنزيلات',
                                'Open the Downloaded File',
                              ),
                              description: tr(
                                'اضغط على إشعار اكتمال التنزيل أو افتح تطبيق «الملفات / Downloads» واختر الملف.',
                                'Tap the download notification or open your Files / Downloads app and select the APK.',
                              ),
                            ),
                            const SizedBox(height: 12),
                            _InstallStepTile(
                              number: '3',
                              icon: Icons.security_rounded,
                              title: tr(
                                'السماح بالتثبيت وإكمال التثبيت',
                                'Allow & Complete Installation',
                              ),
                              description: tr(
                                'إذا ظهرت رسالة أمان، اختر «الإعدادات ← السماح من هذا المصدر» ثم اضغط «تثبيت».',
                                'If prompted by Android security, tap "Settings → Allow from this source", then tap "Install".',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallStepTile extends StatelessWidget {
  final String number;
  final IconData icon;
  final String title;
  final String description;

  const _InstallStepTile({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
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
              color: const Color(0xFF16A34A),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              number,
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
                    Icon(icon, size: 18, color: const Color(0xFF16A34A)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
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
                    fontSize: 12.5,
                    height: 1.45,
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
}
