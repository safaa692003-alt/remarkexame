import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_exam_grader/models/exam.dart';
import 'package:smart_exam_grader/models/student_submission.dart';
import 'package:smart_exam_grader/services/export_service.dart';
import 'package:smart_exam_grader/services/pdf_sheet_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleExam = Exam(
    id: 'exam-1',
    title: 'امتحان النصف الاول',
    subject: 'الرياضيات',
    questionCount: 10,
    choiceCount: 4,
    pointsPerQuestion: 1.0,
    labelStyle: ChoiceLabelStyle.arabic,
    answerKey: {for (int i = 1; i <= 10; i++) i: i % 4},
    createdAt: DateTime(2026, 1, 1),
  );

  final sampleSubmission = StudentSubmission(
    id: 'sub-1',
    examId: 'exam-1',
    studentName: 'صفاء هادي',
    studentId: '1001',
    studentEmail: 'safaa@example.com',
    score: 3,
    maxScore: 10,
    correctCount: 3,
    wrongCount: 7,
    blankCount: 0,
    multipleCount: 0,
    questionResults: [
      for (int i = 1; i <= 10; i++)
        QuestionResult(
          questionNumber: i,
          selectedChoice: i <= 3 ? i % 4 : (i + 1) % 4,
          correctChoice: i % 4,
          status: i <= 3 ? AnswerStatus.correct : AnswerStatus.wrong,
          fillRatios: const [0.1, 0.8, 0.1, 0.1],
        ),
    ],
    gradedAt: DateTime(2026, 12, 25, 8, 40),
  );

  test('PdfSheetGenerator generates valid non-empty A4 PDF for Arabic exam', () async {
    final bytes = await PdfSheetGenerator.generateBubbleSheet(sampleExam);
    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('PdfSheetGenerator generates valid A4 PDF for individual graded paper', () async {
    final bytes = await PdfSheetGenerator.generateGradedPaperPdf(
      exam: sampleExam,
      submission: sampleSubmission,
    );
    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('ExportService builds valid XLSX with separate cells for each field', () {
    final bytes = ExportService.buildExamResultsXlsxBytes(
      exam: sampleExam,
      submissions: [sampleSubmission],
    );
    expect(bytes, isNotEmpty);
    // ZIP magic header PK\x03\x04
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
    expect(bytes[2], 0x03);
    expect(bytes[3], 0x04);

    // Since entries are stored uncompressed in ZIP, XML content is directly inspectable
    final content = utf8.decode(bytes, allowMalformed: true);
    expect(content, contains('rightToLeft="1"'));
    expect(content, contains('<c r="A1"'));
    expect(content, contains('<c r="P1"'));
    expect(content, contains('<c r="D2" t="inlineStr" s="2"><is><t>صفاء هادي</t></is></c>'));
    expect(content, contains('<c r="G2" s="2"><v>3.0</v></c>'));
    expect(content, contains('<c r="I2" t="inlineStr" s="2"><is><t>30.0%</t></is></c>'));
    expect(content, contains('<c r="O2" t="inlineStr" s="2"><is><t>2026-12-25</t></is></c>'));
    expect(content, contains('<c r="P2" t="inlineStr" s="2"><is><t>08:40</t></is></c>'));
  });
}
