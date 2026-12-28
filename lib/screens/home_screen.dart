import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import '../services/desktop_scanner_service.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../services/storage_service.dart';
import '../widgets/language_switcher_button.dart';
import '../widgets/pricing_plans_widget.dart';
import 'desktop_scanner_screen.dart';
import 'exam_editor_screen.dart';
import 'results_screen.dart';
import 'scanner_screen.dart';
import 'sheet_preview_screen.dart';
import 'subscription_screen.dart';

class HomeScreen extends StatefulWidget {
  final UserLicenseInfo? license;
  final ValueChanged<UserLicenseInfo>? onLicenseChanged;
  final VoidCallback? onSignedOut;

  const HomeScreen({
    super.key,
    this.license,
    this.onLicenseChanged,
    this.onSignedOut,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Exam> _exams = [];
  Map<String, List<StudentSubmission>> _submissionsByExam = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final exams = await StorageService.instance.loadExams();
    final allSubs = await StorageService.instance.loadAllSubmissions();
    final grouped = <String, List<StudentSubmission>>{};
    for (final s in allSubs) {
      grouped.putIfAbsent(s.examId, () => []).add(s);
    }
    if (!mounted) return;
    setState(() {
      _exams = exams;
      _submissionsByExam = grouped;
      _loading = false;
    });
  }

  int get _totalPapers =>
      _submissionsByExam.values.fold(0, (sum, list) => sum + list.length);

  Future<void> _openExamEditor({Exam? exam}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ExamEditorScreen(existingExam: exam)),
    );
    if (saved == true) {
      await _loadData();
    }
  }

  Future<void> _openScanner(Exam exam) async {
    if (exam.answerKey.length < exam.questionCount) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('مفتاح الإجابة غير مكتمل', 'Incomplete Answer Key')),
          content: Text(
            tr(
              'تم تحديد إجابات ${exam.answerKey.length} من أصل ${exam.questionCount} سؤال. هل تريد المتابعة بالتصحيح؟',
              'Answers are set for ${exam.answerKey.length} of ${exam.questionCount} questions. Continue grading?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('تعديل المفتاح', 'Edit Answer Key')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('متابعة', 'Continue')),
            ),
          ],
        ),
      );
      if (proceed != true) {
        if (mounted) await _openExamEditor(exam: exam);
        return;
      }
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DesktopScannerService.useDesktopOrWebHub
            ? DesktopScannerScreen(
                exam: exam,
                license: widget.license,
                onLicenseChanged: widget.onLicenseChanged,
                onSignedOut: widget.onSignedOut,
              )
            : ScannerScreen(exam: exam),
      ),
    );
    await _loadData();
  }

  Future<void> _openResults(Exam exam) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ResultsScreen(exam: exam),
      ),
    );
    await _loadData();
  }

  Future<void> _openGradedPapersOverview() async {
    if (_exams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('لا توجد امتحانات بعد', 'No exams yet'))),
      );
      return;
    }
    if (_exams.length == 1) {
      await _openResults(_exams.first);
      return;
    }
    final examsWithPapers = _exams
        .where((e) => (_submissionsByExam[e.id] ?? []).isNotEmpty)
        .toList();
    if (examsWithPapers.length == 1) {
      await _openResults(examsWithPapers.first);
      return;
    }
    final listToShow = examsWithPapers.isNotEmpty ? examsWithPapers : _exams;
    final selected = await showModalBottomSheet<Exam>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                tr(
                  'اختر الامتحان لعرض الأوراق المصححة',
                  'Select an exam to view graded papers',
                ),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            for (final exam in listToShow)
              ListTile(
                leading: const Icon(Icons.assignment_turned_in_outlined),
                title: Text(exam.title),
                trailing: Text(
                  tr(
                    '${(_submissionsByExam[exam.id] ?? []).length} ورقة',
                    '${(_submissionsByExam[exam.id] ?? []).length} sheets',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () => Navigator.pop(ctx, exam),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      await _openResults(selected);
    }
  }

  Future<void> _printBubbleSheet(Exam exam) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SheetPreviewScreen(exam: exam),
      ),
    );
  }

  Future<void> _confirmDeleteExam(Exam exam) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف الامتحان', 'Delete Exam')),
        content: Text(
          tr(
            'هل أنت متأكد من حذف "${exam.title}" وجميع نتائج الطلاب المرتبطة به؟',
            'Are you sure you want to delete "${exam.title}" and all linked student results?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await StorageService.instance.deleteExam(exam.id);
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final theme = Theme.of(context);
    final license = widget.license;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/app_logo.png',
                width: 30,
                height: 30,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              tr('مصحح الاختبارات', 'Smart Exam Grader'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('الباقات والأسعار', 'Pricing & Plans'),
            onPressed: () => showPricingPlansSheet(context),
            icon: const Icon(
              Icons.sell_outlined,
              color: Color(0xFF1D4ED8),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Center(child: LanguageSwitcherButton(compact: true)),
          ),
          if (license != null && license.state == LicenseState.activeTrial)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: ActionChip(
                avatar: const Icon(Icons.timer_outlined, size: 16),
                label: Text(
                  tr(
                    'تجربة: ${license.daysRemaining} يوم',
                    'Trial: ${license.daysRemaining}d',
                  ),
                ),
                tooltip: tr('تفعيل الاشتراك', 'Activate License'),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SubscriptionScreen(
                        license: license,
                        canDismiss: true,
                        onLicenseUpdated: (u) => widget.onLicenseChanged?.call(u),
                        onSignedOut: () => widget.onSignedOut?.call(),
                      ),
                    ),
                  );
                },
              ),
            ),
          if (license != null)
            IconButton(
              tooltip: tr('تسجيل الخروج', 'Sign Out'),
              onPressed: () async {
                await LicenseService.instance.signOut();
                widget.onSignedOut?.call();
              },
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                  // Dashboard Summary Banner
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          theme.colorScheme.primary,
                          theme.colorScheme.primary.withValues(alpha: 0.82),
                        ],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kIsWeb
                              ? tr(
                                  'تصحيح أوراق الامتحانات عبر الصور وملفات PDF',
                                  'Grade Exam Sheets via Images & PDF',
                                )
                              : DesktopScannerService.isDesktop
                                  ? tr(
                                      'تصحيح أوراق الامتحانات بالماسح الضوئي والصور',
                                      'Grade Exam Sheets via Scanner & Images',
                                    )
                                  : tr(
                                      'تصحيح أوراق الامتحانات بالكاميرا',
                                      'Grade Exam Sheets with Camera',
                                    ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          kIsWeb
                              ? tr(
                                  'أنشئ امتحاناً، اطبع ورقة التظليل (OMR)، ثم ارفع صور أوراق الطلاب أو ملف PDF للتصحيح الفوري.',
                                  'Create an exam, print the OMR bubble sheet, then upload student sheet images or PDFs for instant grading.',
                                )
                              : DesktopScannerService.isDesktop
                                  ? tr(
                                      'أنشئ امتحاناً، اطبع ورقة التظليل (OMR)، ثم امسح أوراق الطلاب بالماسح الضوئي أو استورد صورها وملفات PDF للتصحيح الفوري.',
                                      'Create an exam, print the OMR sheet, then scan papers or import images/PDFs for instant grading.',
                                    )
                                  : tr(
                                      'أنشئ امتحاناً، اطبع ورقة التظليل (OMR)، ثم صوّر أوراق الطلاب للتصحيح الفوري.',
                                      'Create an exam, print the OMR bubble sheet, then scan student sheets with your camera.',
                                    ),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _StatBadge(
                              icon: Icons.assignment_outlined,
                              label: tr('الامتحانات', 'Exams'),
                              value: '${_exams.length}',
                            ),
                            const SizedBox(width: 12),
                            _StatBadge(
                              icon: Icons.document_scanner_outlined,
                              label: tr('الأوراق المصححة', 'Graded Sheets'),
                              value: '$_totalPapers',
                              onTap: _openGradedPapersOverview,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('امتحاناتي', 'My Exams'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_exams.isNotEmpty)
                        Text(
                          tr('${_exams.length} امتحان', '${_exams.length} exams'),
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (_exams.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 40,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.quiz_outlined,
                              size: 56,
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              tr('لا توجد امتحانات بعد', 'No exams yet'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tr(
                                'اضغط على زر "امتحان جديد" بالأسفل لإعداد أول امتحان ومفتاح إجابته.',
                                'Tap "New Exam" below to set up your first exam and answer key.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final exam in _exams) _buildExamCard(exam),
                ],
              ),
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openExamEditor(),
        icon: const Icon(Icons.add),
        label: Text(tr('امتحان جديد', 'New Exam')),
      ),
      bottomNavigationBar: Container(
        color: const Color(0xFF0F2643),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.copyright_rounded,
                  color: Color(0xFFEAB308),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  tr('جميع الحقوق محفوظة N.Z', 'All Rights Reserved © N.Z'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExamCard(Exam exam) {
    final subs = _submissionsByExam[exam.id] ?? [];
    final avgPct = subs.isEmpty
        ? null
        : subs.fold<double>(0, (s, e) => s + e.percentage) / subs.length;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exam.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${exam.subject.isNotEmpty ? '${exam.subject} • ' : ''}'
                        '${tr('${exam.questionCount} سؤال • ${exam.choiceCount} اختيارات', '${exam.questionCount} questions • ${exam.choiceCount} choices')}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'edit') _openExamEditor(exam: exam);
                    if (action == 'print') _printBubbleSheet(exam);
                    if (action == 'delete') _confirmDeleteExam(exam);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(tr('تعديل الامتحان والمفتاح', 'Edit Exam & Answer Key')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'print',
                      child: ListTile(
                        leading: const Icon(Icons.print_outlined),
                        title: Text(tr('طباعة / مشاركة ورقة الإجابة', 'Print / Share Answer Sheet')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        leading: const Icon(Icons.delete_outline, color: Colors.red),
                        title: Text(
                          tr('حذف الامتحان', 'Delete Exam'),
                          style: const TextStyle(color: Colors.red),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.people_outline, size: 16),
                  label: Text(
                    tr('${subs.length} ورقة مصححة', '${subs.length} graded'),
                  ),
                  tooltip: tr('عرض الأوراق المصححة', 'View Graded Papers'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _openResults(exam),
                ),
                const SizedBox(width: 8),
                if (avgPct != null)
                  ActionChip(
                    avatar: const Icon(Icons.analytics_outlined, size: 16),
                    label: Text(
                      tr(
                        'المتوسط ${avgPct.toStringAsFixed(0)}%',
                        'Avg ${avgPct.toStringAsFixed(0)}%',
                      ),
                    ),
                    tooltip: tr('عرض النتائج والإحصائيات', 'View Results & Stats'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openResults(exam),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openScanner(exam),
                    icon: Icon(
                      DesktopScannerService.useDesktopOrWebHub
                          ? Icons.document_scanner_outlined
                          : Icons.camera_alt_outlined,
                      size: 18,
                    ),
                    label: Text(
                      kIsWeb
                          ? tr('تصحيح (صور / PDF)', 'Grade (Images / PDF)')
                          : DesktopScannerService.isDesktop
                              ? tr('تصحيح (سكانر / صور)', 'Grade (Scanner / Images)')
                              : tr('تصحيح بالكاميرا', 'Grade with Camera'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _printBubbleSheet(exam),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: Text(tr('الورقة', 'Sheet')),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: tr('عرض النتائج', 'View Results'),
                  onPressed: () => _openResults(exam),
                  icon: const Icon(Icons.bar_chart_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _StatBadge({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
