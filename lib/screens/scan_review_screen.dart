import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import '../services/locale_service.dart';
import '../services/omr_processor.dart';
import '../services/storage_service.dart';

class ScanReviewScreen extends StatefulWidget {
  final Exam exam;
  final OmrScanOutput scanOutput;

  const ScanReviewScreen({
    super.key,
    required this.exam,
    required this.scanOutput,
  });

  @override
  State<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends State<ScanReviewScreen> {
  final _nameController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _emailController = TextEditingController();
  late List<QuestionResult> _results;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _results = List<QuestionResult>.from(widget.scanOutput.questionResults);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _studentIdController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  int get _correctCount =>
      _results.where((r) => r.status == AnswerStatus.correct).length;
  int get _wrongCount =>
      _results.where((r) => r.status == AnswerStatus.wrong).length;
  int get _blankCount =>
      _results.where((r) => r.status == AnswerStatus.blank).length;
  int get _multipleCount =>
      _results.where((r) => r.status == AnswerStatus.multiple).length;
  double get _score => _correctCount * widget.exam.pointsPerQuestion;
  double get _percentage =>
      widget.exam.maxScore > 0 ? (_score / widget.exam.maxScore) * 100 : 0;

  /// Flip all detected answers between LTR (A B C D) and RTL (D C B A) in one tap.
  void _flipChoiceOrder() {
    final n = widget.exam.choiceCount;
    setState(() {
      _results = _results.map((r) {
        final flippedRatios = r.fillRatios.reversed.toList();
        int? newChoice;
        if (r.selectedChoice != null) {
          newChoice = (n - 1) - r.selectedChoice!;
        }
        AnswerStatus newStatus;
        if (r.status == AnswerStatus.multiple) {
          newStatus = AnswerStatus.multiple;
        } else if (newChoice == null) {
          newStatus = AnswerStatus.blank;
        } else if (r.correctChoice != null && newChoice == r.correctChoice) {
          newStatus = AnswerStatus.correct;
        } else {
          newStatus = AnswerStatus.wrong;
        }
        return QuestionResult(
          questionNumber: r.questionNumber,
          selectedChoice: newChoice,
          correctChoice: r.correctChoice,
          status: newStatus,
          fillRatios: flippedRatios,
        );
      }).toList();
    });
  }

  /// Allows teacher to manually adjust any detected question answer
  void _overrideQuestion(int index, int? newChoice) {
    final current = _results[index];
    AnswerStatus newStatus;
    if (newChoice == null) {
      newStatus = AnswerStatus.blank;
    } else if (current.correctChoice != null &&
        newChoice == current.correctChoice) {
      newStatus = AnswerStatus.correct;
    } else {
      newStatus = AnswerStatus.wrong;
    }

    setState(() {
      _results[index] = current.copyWith(
        selectedChoice: newChoice,
        clearSelectedChoice: newChoice == null,
        status: newStatus,
      );
    });
  }

  /// Determine which choice indices were flagged as shaded for a `multiple` row.
  Set<int> _multipleDetectedChoices(QuestionResult r) {
    if (r.status != AnswerStatus.multiple || r.fillRatios.isEmpty) {
      return const {};
    }
    final minVal = r.fillRatios.reduce(math.min);
    final flagged = <int>{};
    for (int c = 0; c < r.fillRatios.length; c++) {
      if (r.fillRatios[c] >= OmrProcessor.fillThreshold &&
          (r.fillRatios[c] - minVal) >= OmrProcessor.relativeDeltaThreshold) {
        flagged.add(c);
      }
    }
    return flagged;
  }

  Future<void> _save({required bool scanNext}) async {
    setState(() => _saving = true);
    try {
      final id = const Uuid().v4();
      final imgPath = await StorageService.instance.saveAnnotatedImage(
        id,
        widget.scanOutput.annotatedImagePng,
      );

      final name = _nameController.text.trim();
      final submission = StudentSubmission(
        id: id,
        examId: widget.exam.id,
        studentName: name.isEmpty ? 'طالب ${DateTime.now().millisecond}' : name,
        studentId: _studentIdController.text.trim(),
        studentEmail: _emailController.text.trim(),
        score: _score,
        maxScore: widget.exam.maxScore,
        correctCount: _correctCount,
        wrongCount: _wrongCount,
        blankCount: _blankCount,
        multipleCount: _multipleCount,
        questionResults: _results,
        gradedAt: DateTime.now(),
        annotatedImagePath: imgPath,
      );

      await StorageService.instance.saveSubmission(submission);
      if (!mounted) return;
      Navigator.pop(context, scanNext);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final labels = widget.exam.choiceLabels;
    final scoreColor =
        _percentage >= 50 ? Colors.green.shade700 : Colors.red.shade700;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('مراجعة التصحيح', 'Review Grading')),
        actions: [
          TextButton.icon(
            onPressed: _saving ? null : () => Navigator.pop(context, true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(tr('إعادة التصوير', 'Rescan')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.scanOutput.autoGridDetected)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.auto_fix_high_rounded,
                      color: Colors.blue.shade700),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'تم التعرف تلقائياً على شبكة الدوائر. إذا كان ترتيب الحروف معكوساً (D C B A)، اضغط عكس الترتيب.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton.icon(
                    onPressed: _flipChoiceOrder,
                    icon: const Icon(Icons.swap_horiz, size: 16),
                    label: const Text('عكس'),
                  ),
                ],
              ),
            )
          else if (!widget.scanOutput.allMarkersDetected)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.shade400),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.orange),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'لم يتم التقاط جميع المربعات السوداء الأربعة بوضوح. قد تكون القراءة غير دقيقة؛ يُفضّل إعادة التصوير مع إظهار الزوايا الأربع بالكامل.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.camera_alt_outlined, size: 16),
                      label: const Text('إعادة التصوير الآن'),
                    ),
                  ),
                ],
              ),
            ),

          // Score Summary Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('النتيجة النهائية', 'Final Score'),
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_score.toStringAsFixed(_score % 1 == 0 ? 0 : 1)} / ${widget.exam.maxScore.toStringAsFixed(widget.exam.maxScore % 1 == 0 ? 0 : 1)}',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: scoreColor,
                            ),
                          ),
                        ],
                      ),
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: scoreColor.withValues(alpha: 0.12),
                        child: Text(
                          '${_percentage.toStringAsFixed(0)}%',
                          style: TextStyle(
                            color: scoreColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _CountPill(tr('صحيحة', 'Correct'), _correctCount, Colors.green),
                      _CountPill(tr('خاطئة', 'Wrong'), _wrongCount, Colors.red),
                      _CountPill(tr('فارغة', 'Blank'), _blankCount, Colors.grey),
                      if (_multipleCount > 0)
                        _CountPill(tr('مكررة', 'Multiple'), _multipleCount, Colors.orange),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Student Details
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('بيانات الطالب', 'Student Details'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: tr('اسم الطالب', 'Student Name'),
                            hintText: tr('اكتب اسم الطالب', 'Enter student name'),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _studentIdController,
                          decoration: InputDecoration(
                            labelText: tr('رقم الجلوس', 'Student ID'),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: tr(
                        'البريد الإلكتروني للطالب (اختياري)',
                        'Student Email (Optional)',
                      ),
                      hintText: 'student@example.com',
                      prefixIcon: const Icon(Icons.email_outlined, size: 20),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Annotated Warped Image Preview (Pinch to Zoom)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'صورة الورقة المصححة (اسحب للتكبير)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'أخضر: إجابة صحيحة  •  أحمر: إجابة خاطئة  •  أزرق: مفتاح الإجابة  •  برتقالي: مكررة',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 360,
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 4.0,
                    child: Image.memory(
                      widget.scanOutput.annotatedImagePng,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Detailed Question-by-Question Review with Manual Override
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'تفاصيل إجابات الأسئلة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اضغط على أي حرف لتعديل إجابة الطالب يدوياً (الضغط مرة أخرى يلغي التحديد).',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 10),
                  const Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _LegendDot(color: Colors.green, label: 'إجابة صحيحة'),
                      _LegendDot(color: Colors.red, label: 'إجابة خاطئة'),
                      _LegendDot(
                        color: Colors.blue,
                        label: 'مفتاح الإجابة',
                        outlined: true,
                      ),
                      _LegendDot(color: Colors.orange, label: 'تظليل مكرر'),
                    ],
                  ),
                  const Divider(height: 20),
                  for (int i = 0; i < _results.length; i++)
                    _buildQuestionRow(i, _results[i], labels),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : () => _save(scanNext: false),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ وإنهاء'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving ? null : () => _save(scanNext: true),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('حفظ ومسح الورقة التالية'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildQuestionRow(int index, QuestionResult r, List<String> labels) {
    final (statusColor, statusText) = switch (r.status) {
      AnswerStatus.correct => (Colors.green.shade700, 'صحيحة'),
      AnswerStatus.wrong => (Colors.red.shade700, 'خاطئة'),
      AnswerStatus.blank => (Colors.grey.shade600, 'فارغة'),
      AnswerStatus.multiple => (Colors.orange.shade800, 'مكررة'),
    };

    final multipleSet = _multipleDetectedChoices(r);
    final studentLabel = r.status == AnswerStatus.multiple
        ? (multipleSet.isEmpty
            ? 'أكثر من خيار'
            : multipleSet.map((c) => labels[c]).join(' و '))
        : (r.selectedChoice != null && r.selectedChoice! < labels.length
            ? labels[r.selectedChoice!]
            : 'بدون إجابة');
    final correctLabel =
        r.correctChoice != null && r.correctChoice! < labels.length
            ? labels[r.correctChoice!]
            : 'غير محدد';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'س${r.questionNumber}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'الطالب: $studentLabel  |  الصحيح: $correctLabel',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(labels.length, (c) {
              final isSelected = r.selectedChoice == c;
              final isCorrectKey = r.correctChoice == c;
              final isMultipleHit = multipleSet.contains(c);

              Color bgColor = Colors.white;
              Color textColor = Colors.black87;
              Color borderColor = Colors.grey.shade300;
              double borderWidth = 1.2;

              if (isSelected) {
                bgColor = isCorrectKey
                    ? Colors.green.shade600
                    : Colors.red.shade600;
                textColor = Colors.white;
                borderColor = bgColor;
                borderWidth = 2.0;
              } else if (isMultipleHit) {
                bgColor = Colors.orange.shade100;
                textColor = Colors.orange.shade900;
                borderColor = Colors.orange.shade700;
                borderWidth = 2.0;
              }

              if (isCorrectKey && !isSelected) {
                borderColor = Colors.blue.shade700;
                borderWidth = 2.2;
                if (!isMultipleHit) {
                  bgColor = Colors.blue.shade50;
                  textColor = Colors.blue.shade900;
                }
              }

              return InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _overrideQuestion(index, isSelected ? null : c),
                child: Container(
                  width: 42,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: borderColor,
                      width: borderWidth,
                    ),
                  ),
                  child: Text(
                    labels[c],
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: textColor,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool outlined;

  const _LegendDot({
    required this.color,
    required this.label,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: outlined ? color.withValues(alpha: 0.12) : color,
            border: Border.all(color: color, width: 2),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11.5)),
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _CountPill(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }
}
