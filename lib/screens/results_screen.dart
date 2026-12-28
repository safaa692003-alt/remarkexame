import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import '../services/export_service.dart';
import '../services/locale_service.dart';
import '../services/storage_service.dart';
import 'sheet_preview_screen.dart';

class ResultsScreen extends StatefulWidget {
  final Exam exam;
  const ResultsScreen({super.key, required this.exam});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  List<StudentSubmission> _submissions = [];
  bool _loading = true;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final subs =
        await StorageService.instance.loadSubmissionsForExam(widget.exam.id);
    if (!mounted) return;
    setState(() {
      _submissions = subs;
      _selectedIds.removeWhere((id) => !subs.any((s) => s.id == id));
      if (_selectedIds.isEmpty) _selectionMode = false;
      _loading = false;
    });
  }

  Future<void> _exportCsv() async {
    if (_submissions.isEmpty) return;
    try {
      await ExportService.exportExamResultsCsv(
        exam: widget.exam,
        submissions: _submissions,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('تعذر تصدير الملف: $e', 'Failed to export file: $e')),
        ),
      );
    }
  }

  Future<void> _confirmDeleteSingle(StudentSubmission s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف ورقة الطالب', 'Delete Student Sheet')),
        content: Text(
          tr(
            'هل أنت متأكد من حذف الورقة المصححة للطالب "${s.studentName}"؟ لا يمكن التراجع عن هذا الإجراء.',
            'Are you sure you want to delete the graded sheet for "${s.studentName}"? This cannot be undone.',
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
    if (confirmed != true) return;
    await StorageService.instance.deleteSubmission(s.id);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'تم حذف ورقة "${s.studentName}"',
            'Deleted sheet for "${s.studentName}"',
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف الأوراق المحددة', 'Delete Selected Sheets')),
        content: Text(
          tr(
            'هل أنت متأكد من حذف $count ورقة مصححة؟ لا يمكن التراجع عن هذا الإجراء.',
            'Are you sure you want to delete $count graded sheets? This cannot be undone.',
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
            child: Text(tr('حذف المحدد', 'Delete Selected')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await StorageService.instance.deleteSubmissions(_selectedIds.toList());
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('تم حذف $count ورقة مصححة', 'Deleted $count graded sheets'),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAll() async {
    if (_submissions.isEmpty) return;
    final count = _submissions.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف جميع الأوراق المصححة', 'Delete All Graded Sheets')),
        content: Text(
          tr(
            'هل أنت متأكد من حذف جميع الأوراق المصححة ($count ورقة) لهذا الامتحان؟',
            'Are you sure you want to delete all $count graded sheets for this exam?',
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
            child: Text(tr('حذف الكل', 'Delete All')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await StorageService.instance.deleteAllSubmissionsForExam(widget.exam.id);
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('تم حذف جميع الأوراق المصححة', 'Deleted all graded sheets'),
        ),
      ),
    );
  }

  Future<void> _showEmailStudentDialog(StudentSubmission s) async {
    final emailCtrl = TextEditingController(text: s.studentEmail);
    final recipient = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.email_outlined, color: Theme.of(ctx).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('إرسال الورقة بالإيميل', 'Email Graded Sheet')),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('الطالب: ${s.studentName}', 'Student: ${s.studentName}'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              '${tr('الدرجة', 'Score')}: ${s.score.toStringAsFixed(s.score % 1 == 0 ? 0 : 1)} / ${s.maxScore.toStringAsFixed(s.maxScore % 1 == 0 ? 0 : 1)} (${s.percentage.toStringAsFixed(1)}%)',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autofocus: s.studentEmail.isEmpty,
              decoration: InputDecoration(
                labelText: tr('البريد الإلكتروني للطالب', 'Student Email'),
                hintText: 'student@example.com',
                prefixIcon: const Icon(Icons.alternate_email, size: 18),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'سيتم إرفاق صورة الورقة المصححة مع ملخص الدرجة وتفاصيل الإجابات.',
                'The graded sheet image, score summary, and answer details will be attached.',
              ),
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, emailCtrl.text.trim()),
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(tr('إرسال', 'Send')),
          ),
        ],
      ),
    );
    emailCtrl.dispose();

    if (recipient == null) return;

    // Persist updated email on the student record for future use
    StudentSubmission updated = s;
    if (recipient != s.studentEmail) {
      updated = s.copyWith(studentEmail: recipient);
      await StorageService.instance.saveSubmission(updated);
      await _load();
    }

    try {
      await ExportService.emailStudentSubmission(
        exam: widget.exam,
        submission: updated,
        recipientEmail: recipient,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر فتح تطبيق البريد الإلكتروني: $e')),
      );
    }
  }

  Future<void> _printSubmission(StudentSubmission s) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SheetPreviewScreen(
          exam: widget.exam,
          submission: s,
        ),
      ),
    );
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(id);
        _selectionMode = true;
      }
    });
  }

  void _showSubmissionDetails(StudentSubmission s) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.studentName,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      if (s.studentId.isNotEmpty)
                        Text('الرقم: ${s.studentId}',
                            style: const TextStyle(color: Colors.grey)),
                      if (s.studentEmail.isNotEmpty)
                        Text(s.studentEmail,
                            style: TextStyle(
                                color: Colors.blue.shade700, fontSize: 12.5)),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'طباعة الورقة',
                  onPressed: () {
                    Navigator.pop(ctx);
                    _printSubmission(s);
                  },
                  icon: const Icon(Icons.print_outlined),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'إرسال بالإيميل',
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showEmailStudentDialog(s);
                  },
                  icon: const Icon(Icons.email_outlined),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'حذف الورقة',
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    backgroundColor: Colors.red.shade50,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _confirmDeleteSingle(s);
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'الدرجة: ${s.score.toStringAsFixed(s.score % 1 == 0 ? 0 : 1)} / ${s.maxScore.toStringAsFixed(s.maxScore % 1 == 0 ? 0 : 1)} (${s.percentage.toStringAsFixed(1)}%)',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (s.annotatedImagePath != null)
              FutureBuilder<Uint8List?>(
                future: StorageService.instance
                    .loadAnnotatedImageBytes(s.annotatedImagePath),
                builder: (context, snap) {
                  final bytes = snap.data;
                  if (bytes == null) return const SizedBox.shrink();
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      maxScale: 4,
                      child: Image.memory(bytes),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final count = _submissions.length;
    final avgPct = count == 0
        ? 0.0
        : _submissions.fold<double>(0, (s, e) => s + e.percentage) / count;
    final highest = count == 0
        ? 0.0
        : _submissions.map((e) => e.score).reduce((a, b) => a > b ? a : b);
    final lowest = count == 0
        ? 0.0
        : _submissions.map((e) => e.score).reduce((a, b) => a < b ? a : b);
    final passCount = _submissions.where((s) => s.percentage >= 50).length;
    final passRate = count == 0 ? 0.0 : (passCount / count) * 100.0;

    return Scaffold(
      appBar: AppBar(
        leading: _selectionMode
            ? IconButton(
                tooltip: tr('إلغاء التحديد', 'Cancel Selection'),
                onPressed: () => setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                }),
                icon: const Icon(Icons.close),
              )
            : null,
        title: Text(
          _selectionMode
              ? tr(
                  'تم تحديد ${_selectedIds.length} ورقة',
                  '${_selectedIds.length} selected',
                )
              : tr('نتائج: ${widget.exam.title}', 'Results: ${widget.exam.title}'),
        ),
        actions: _selectionMode
            ? [
                IconButton(
                  tooltip: tr('تحديد الكل', 'Select All'),
                  onPressed: () => setState(() {
                    if (_selectedIds.length == _submissions.length) {
                      _selectedIds.clear();
                      _selectionMode = false;
                    } else {
                      _selectedIds.addAll(_submissions.map((s) => s.id));
                    }
                  }),
                  icon: const Icon(Icons.select_all),
                ),
                IconButton(
                  tooltip: tr('حذف المحدد', 'Delete Selected'),
                  onPressed:
                      _selectedIds.isEmpty ? null : _confirmDeleteSelected,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ]
            : [
                if (_submissions.isNotEmpty) ...[
                  IconButton(
                    tooltip: tr('تحديد أوراق للحذف', 'Select Sheets'),
                    onPressed: () => setState(() => _selectionMode = true),
                    icon: const Icon(Icons.checklist_rounded),
                  ),
                  IconButton(
                    tooltip: tr('تصدير إلى Excel (.xlsx)', 'Export to Excel (.xlsx)'),
                    onPressed: _exportCsv,
                    icon: const Icon(Icons.ios_share_rounded),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'delete_all') _confirmDeleteAll();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'delete_all',
                        child: ListTile(
                          leading: const Icon(
                            Icons.delete_sweep_outlined,
                            color: Colors.red,
                          ),
                          title: Text(
                            tr(
                              'حذف جميع الأوراق المصححة',
                              'Delete All Graded Sheets',
                            ),
                            style: const TextStyle(color: Colors.red),
                          ),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _submissions.isEmpty
              ? Center(
                  child: Text(
                    tr(
                      'لا توجد أوراق مصححة لهذا الامتحان بعد.',
                      'No graded sheets for this exam yet.',
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Summary Metrics
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.9,
                      children: [
                        _MetricTile(
                          title: tr('المتوسط العام', 'Average Score'),
                          value: '${avgPct.toStringAsFixed(1)}%',
                          color: Colors.blue,
                        ),
                        _MetricTile(
                          title: tr('نسبة النجاح', 'Pass Rate'),
                          value: '${passRate.toStringAsFixed(0)}%',
                          color: Colors.green,
                        ),
                        _MetricTile(
                          title: tr('أعلى درجة', 'Highest Score'),
                          value: highest.toStringAsFixed(
                              highest % 1 == 0 ? 0 : 1),
                          color: Colors.teal,
                        ),
                        _MetricTile(
                          title: tr('أدنى درجة', 'Lowest Score'),
                          value:
                              lowest.toStringAsFixed(lowest % 1 == 0 ? 0 : 1),
                          color: Colors.orange,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Per-question accuracy summary
                    _buildQuestionAnalyticsCard(),
                    const SizedBox(height: 16),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('قائمة الطلاب ($count)', 'Students ($count)'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _exportCsv,
                          icon: const Icon(Icons.table_view_outlined, size: 18),
                          label: Text(tr('تصدير Excel', 'Export Excel')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    for (final s in _submissions)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        color: _selectedIds.contains(s.id)
                            ? Theme.of(context)
                                .colorScheme
                                .primaryContainer
                                .withValues(alpha: 0.35)
                            : null,
                        child: ListTile(
                          onTap: () {
                            if (_selectionMode) {
                              _toggleSelection(s.id);
                            } else {
                              _showSubmissionDetails(s);
                            }
                          },
                          onLongPress: () => _toggleSelection(s.id),
                          leading: _selectionMode
                              ? Checkbox(
                                  value: _selectedIds.contains(s.id),
                                  onChanged: (_) => _toggleSelection(s.id),
                                )
                              : CircleAvatar(
                                  backgroundColor: s.percentage >= 50
                                      ? Colors.green.shade100
                                      : Colors.red.shade100,
                                  child: Text(
                                    '${s.percentage.toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: s.percentage >= 50
                                          ? Colors.green.shade800
                                          : Colors.red.shade800,
                                    ),
                                  ),
                                ),
                          title: Text(
                            s.studentName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${s.studentId.isNotEmpty ? 'رقم: ${s.studentId} • ' : ''}'
                            '${DateFormat('MM/dd HH:mm').format(s.gradedAt)}'
                            '${s.studentEmail.isNotEmpty ? '\n${s.studentEmail}' : ''}',
                          ),
                          isThreeLine: s.studentEmail.isNotEmpty,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${s.score.toStringAsFixed(s.score % 1 == 0 ? 0 : 1)}/${s.maxScore.toStringAsFixed(s.maxScore % 1 == 0 ? 0 : 1)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                              ),
                              if (!_selectionMode) ...[
                                IconButton(
                                  tooltip: 'طباعة الورقة',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  icon: Icon(Icons.print_outlined,
                                      color: Colors.teal.shade700, size: 20),
                                  onPressed: () => _printSubmission(s),
                                ),
                                IconButton(
                                  tooltip: 'إرسال الورقة بالإيميل',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  icon: Icon(Icons.email_outlined,
                                      color: Colors.blue.shade700, size: 20),
                                  onPressed: () => _showEmailStudentDialog(s),
                                ),
                                IconButton(
                                  tooltip: 'حذف الورقة',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red, size: 20),
                                  onPressed: () => _confirmDeleteSingle(s),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  Widget _buildQuestionAnalyticsCard() {
    final totalStudents = _submissions.length;
    if (totalStudents == 0) return const SizedBox.shrink();

    final correctPerQ = <int, int>{};
    for (int q = 1; q <= widget.exam.questionCount; q++) {
      correctPerQ[q] = 0;
    }
    for (final s in _submissions) {
      for (final qr in s.questionResults) {
        if (qr.isCorrect) {
          correctPerQ[qr.questionNumber] =
              (correctPerQ[qr.questionNumber] ?? 0) + 1;
        }
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'تحليل نسبة الإجابات الصحيحة لكل سؤال',
                'Per-Question Accuracy Analysis',
              ),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(widget.exam.questionCount, (idx) {
                final q = idx + 1;
                final pct = ((correctPerQ[q] ?? 0) / totalStudents) * 100;
                final color = pct >= 70
                    ? Colors.green
                    : (pct >= 40 ? Colors.orange : Colors.red);
                return Container(
                  width: 62,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'س$q',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${pct.toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _MetricTile({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
