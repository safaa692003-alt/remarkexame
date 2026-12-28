import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/exam.dart';
import '../services/locale_service.dart';
import '../services/storage_service.dart';
import '../widgets/language_switcher_button.dart';
import 'sheet_preview_screen.dart';

class ExamEditorScreen extends StatefulWidget {
  final Exam? existingExam;
  const ExamEditorScreen({super.key, this.existingExam});

  @override
  State<ExamEditorScreen> createState() => _ExamEditorScreenState();
}

class _ExamEditorScreenState extends State<ExamEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _subjectController;
  late TextEditingController _pointsController;

  late int _questionCount;
  late int _choiceCount;
  late ChoiceLabelStyle _labelStyle;
  late bool _choicesRightToLeft;
  late Map<int, int> _answerKey;
  late String _examId;
  bool _saving = false;

  static const _questionOptions = [10, 15, 20, 30, 40, 50, 60];

  @override
  void initState() {
    super.initState();
    final e = widget.existingExam;
    _examId = e?.id ?? const Uuid().v4();
    _titleController = TextEditingController(text: e?.title ?? '');
    _subjectController = TextEditingController(text: e?.subject ?? '');
    _pointsController = TextEditingController(
      text: (e?.pointsPerQuestion ?? 1.0).toString(),
    );
    _questionCount = e?.questionCount ?? 20;
    _choiceCount = e?.choiceCount ?? 4;
    _labelStyle = e?.labelStyle ??
        (LocaleService.instance.isEnglish
            ? ChoiceLabelStyle.english
            : ChoiceLabelStyle.arabic);
    _choicesRightToLeft = e?.choicesRightToLeft ?? false;
    _answerKey = Map<int, int>.from(e?.answerKey ?? {});
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _pointsController.dispose();
    super.dispose();
  }

  List<String> get _labels {
    const ar = ['أ', 'ب', 'ج', 'د', 'هـ'];
    const en = ['A', 'B', 'C', 'D', 'E'];
    return (_labelStyle == ChoiceLabelStyle.arabic ? ar : en)
        .take(_choiceCount)
        .toList();
  }

  Exam _buildExamObject() {
    final cleanKey = <int, int>{};
    for (int q = 1; q <= _questionCount; q++) {
      final ans = _answerKey[q];
      if (ans != null && ans < _choiceCount) {
        cleanKey[q] = ans;
      }
    }

    final points = double.tryParse(_pointsController.text.trim()) ?? 1.0;
    final rawTitle = _titleController.text.trim();
    return Exam(
      id: _examId,
      title: rawTitle.isEmpty
          ? tr('امتحان بدون عنوان', 'Untitled Exam')
          : rawTitle,
      subject: _subjectController.text.trim(),
      questionCount: _questionCount,
      choiceCount: _choiceCount,
      pointsPerQuestion: points > 0 ? points : 1.0,
      labelStyle: _labelStyle,
      choicesRightToLeft: _choicesRightToLeft,
      answerKey: cleanKey,
      createdAt: widget.existingExam?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final exam = _buildExamObject();
    await StorageService.instance.saveExam(exam);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _previewAndPrintA4() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final exam = _buildExamObject();
    await StorageService.instance.saveExam(exam);
    if (!mounted) return;
    setState(() => _saving = false);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SheetPreviewScreen(exam: exam),
      ),
    );
  }

  InputDecoration _compactDecoration({
    required String label,
    String? hint,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      prefixIcon: icon != null ? Icon(icon, size: 18) : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      filled: true,
      fillColor: const Color(0xFFFAFCFF),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.5),
      ),
    );
  }

  Widget _buildQuestionRow(int q, ThemeData theme, bool shaded) {
    final labels = _labels;
    final indices = _choicesRightToLeft
        ? List.generate(_choiceCount, (i) => _choiceCount - 1 - i)
        : List.generate(_choiceCount, (i) => i);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: shaded ? const Color(0xFFF8FAFC) : Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '$q',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: Color(0xFF1E3A8A),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.start,
              children: [
                for (final c in indices)
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      setState(() {
                        if (_answerKey[q] == c) {
                          _answerKey.remove(q);
                        } else {
                          _answerKey[q] = c;
                        }
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _answerKey[q] == c
                            ? theme.colorScheme.primary
                            : Colors.white,
                        border: Border.all(
                          color: _answerKey[q] == c
                              ? theme.colorScheme.primary
                              : const Color(0xFFCBD5E1),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        labels[c],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _answerKey[q] == c
                              ? Colors.white
                              : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final theme = Theme.of(context);
    final isEdit = widget.existingExam != null;
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW >= 680;
    final answeredCount =
        _answerKey.entries.where((e) => e.key <= _questionCount).length;

    // Split questions into 2 balanced columns on wide screens (like an A4 OMR sheet)
    final half = (_questionCount / 2).ceil();

    return Scaffold(
      backgroundColor: const Color(0xFFEEF2F7),
      appBar: AppBar(
        title: Text(
          isEdit
              ? tr('تعديل الامتحان', 'Edit Exam')
              : tr('امتحان جديد', 'New Exam'),
        ),
        actions: [
          if (isWide)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Center(child: LanguageSwitcherButton(compact: true)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _previewAndPrintA4,
              icon: const Icon(Icons.print_outlined, size: 17),
              label: Text(tr('طباعة A4', 'Print A4')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check, size: 18),
              label: Text(tr('حفظ', 'Save')),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 794), // A4 proportional width
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 24 : 12,
                vertical: 18,
              ),
              children: [
                // Elegant A4-proportioned sheet card
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.all(isWide ? 24 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header Row with A4 Badge
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.description_outlined,
                              color: Color(0xFF1D4ED8),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('بيانات الامتحان والورقة', 'Exam & Sheet Details'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  tr(
                                    'تنسيق مضبوط تلقائياً للطباعة بمقاس A4 القياسي',
                                    'Automatically formatted for standard A4 printing',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF86EFAC),
                              ),
                            ),
                            child: const Text(
                              'A4 • 210×297 mm',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF166534),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),

                      // Row 1: Title + Subject
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextFormField(
                                controller: _titleController,
                                decoration: _compactDecoration(
                                  label: tr('عنوان الامتحان *', 'Exam Title *'),
                                  hint: tr(
                                    'مثال: اختبار منتصف الفصل الأول',
                                    'e.g. Midterm Exam',
                                  ),
                                  icon: Icons.title_rounded,
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? tr('مطلوب', 'Required')
                                        : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _subjectController,
                                decoration: _compactDecoration(
                                  label: tr('المادة الدراسية', 'Subject'),
                                  hint: tr('مثال: الرياضيات', 'e.g. Mathematics'),
                                  icon: Icons.book_outlined,
                                ),
                              ),
                            ),
                          ],
                        )
                      else ...[
                        TextFormField(
                          controller: _titleController,
                          decoration: _compactDecoration(
                            label: tr('عنوان الامتحان *', 'Exam Title *'),
                            hint: tr(
                              'مثال: اختبار منتصف الفصل الأول',
                              'e.g. Midterm Exam',
                            ),
                            icon: Icons.title_rounded,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? tr('مطلوب', 'Required')
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _subjectController,
                          decoration: _compactDecoration(
                            label: tr('المادة الدراسية', 'Subject'),
                            hint: tr('مثال: الرياضيات', 'e.g. Mathematics'),
                            icon: Icons.book_outlined,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Row 2: Questions + Choices + Points per Question
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue:
                                  _questionOptions.contains(_questionCount)
                                      ? _questionCount
                                      : 20,
                              isExpanded: true,
                              decoration: _compactDecoration(
                                label: tr('عدد الأسئلة', 'Questions'),
                              ),
                              items: _questionOptions
                                  .map(
                                    (n) => DropdownMenuItem(
                                      value: n,
                                      child: Text(tr('$n سؤال', '$n Qs')),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _questionCount = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _choiceCount,
                              isExpanded: true,
                              decoration: _compactDecoration(
                                label: tr('عدد الاختيارات', 'Choices'),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 4,
                                  child: Text(tr('4 اختيارات', '4 choices')),
                                ),
                                DropdownMenuItem(
                                  value: 5,
                                  child: Text(tr('5 اختيارات', '5 choices')),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _choiceCount = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: isWide ? 140 : 100,
                            child: TextFormField(
                              controller: _pointsController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: _compactDecoration(
                                label: tr('درجة السؤال', 'Pts/Q'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Row 3: Compact Format Toggles
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SegmentedButton<ChoiceLabelStyle>(
                            style: SegmentedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: [
                              ButtonSegment(
                                value: ChoiceLabelStyle.arabic,
                                label: Text(
                                  tr('عربي (أ ب ج د)', 'Arabic (أ ب ج د)'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              ButtonSegment(
                                value: ChoiceLabelStyle.english,
                                label: Text(
                                  tr('إنجليزي (A B C D)', 'English (A B C D)'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                            selected: {_labelStyle},
                            onSelectionChanged: (set) {
                              setState(() => _labelStyle = set.first);
                            },
                          ),
                          SegmentedButton<bool>(
                            style: SegmentedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: [
                              ButtonSegment(
                                value: false,
                                label: Text(
                                  tr('يسار ← يمين', 'Left → Right'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text(
                                  tr('يمين ← يسار', 'Right → Left'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                            selected: {_choicesRightToLeft},
                            onSelectionChanged: (set) {
                              setState(() => _choicesRightToLeft = set.first);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Answer Key A4-Style Sheet Card
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.all(isWide ? 24 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.checklist_rtl_rounded,
                                  color: Color(0xFF15803D),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('مفتاح الإجابة الصحيحة', 'Answer Key'),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    tr(
                                      'اضغط على الدائرة الصحيحة لكل سؤال',
                                      'Tap the correct bubble for each question',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: answeredCount == _questionCount
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$answeredCount / $_questionCount',
                              style: TextStyle(
                                color: answeredCount == _questionCount
                                    ? const Color(0xFF166534)
                                    : const Color(0xFF1D4ED8),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22),

                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  for (int q = 1; q <= half; q++)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: _buildQuestionRow(
                                        q,
                                        theme,
                                        q.isEven,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              width: 1,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              color: const Color(0xFFE2E8F0),
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  for (int q = half + 1;
                                      q <= _questionCount;
                                      q++)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: _buildQuestionRow(
                                        q,
                                        theme,
                                        (q - half).isEven,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          children: [
                            for (int q = 1; q <= _questionCount; q++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: _buildQuestionRow(q, theme, q.isEven),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _previewAndPrintA4,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: Text(
                        tr('معاينة وطباعة الورقة (A4)', 'Preview & Print A4 Sheet'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(tr('حفظ الامتحان', 'Save Exam')),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
