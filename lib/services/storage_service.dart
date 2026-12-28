import 'dart:convert';
import 'dart:typed_data';
import '../models/exam.dart';
import '../models/student_submission.dart';
import 'admin_analytics_service.dart';
import 'storage_backend.dart' as backend;

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  Future<List<Exam>> loadExams() async {
    try {
      final raw = await backend.readTextKey('exams');
      if (raw == null || raw.trim().isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      final exams = list
          .map((e) => Exam.fromJson(e as Map<String, dynamic>))
          .toList();
      exams.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return exams;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveExam(Exam exam) async {
    final exams = await loadExams();
    final index = exams.indexWhere((e) => e.id == exam.id);
    final isNew = index < 0;
    if (index >= 0) {
      exams[index] = exam;
    } else {
      exams.insert(0, exam);
    }
    await backend.writeTextKey(
      'exams',
      jsonEncode(exams.map((e) => e.toJson()).toList()),
    );
    await AdminAnalyticsService.instance.logActivity(
      action: isNew ? 'إنشاء اختبار جديد' : 'تعديل اختبار',
      details: '${exam.title} (${exam.questionCount} سؤال)',
      examDelta: isNew ? 1 : 0,
    );
  }

  Future<void> deleteExam(String examId) async {
    final exams = await loadExams();
    final removedExam = exams.where((e) => e.id == examId).toList();
    final title = removedExam.isNotEmpty ? removedExam.first.title : examId;
    exams.removeWhere((e) => e.id == examId);
    await backend.writeTextKey(
      'exams',
      jsonEncode(exams.map((e) => e.toJson()).toList()),
    );

    final submissions = await loadAllSubmissions();
    final removed = submissions.where((s) => s.examId == examId).toList();
    for (final s in removed) {
      await backend.deleteImage(s.annotatedImagePath);
    }
    submissions.removeWhere((s) => s.examId == examId);
    await backend.writeTextKey(
      'submissions',
      jsonEncode(submissions.map((e) => e.toJson()).toList()),
    );
    await AdminAnalyticsService.instance.logActivity(
      action: 'حذف اختبار',
      details: 'تم حذف الاختبار: $title',
      examDelta: -1,
      gradedPaperDelta: -removed.length,
    );
  }

  Future<List<StudentSubmission>> loadAllSubmissions() async {
    try {
      final raw = await backend.readTextKey('submissions');
      if (raw == null || raw.trim().isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      final subs = list
          .map((e) => StudentSubmission.fromJson(e as Map<String, dynamic>))
          .toList();
      subs.sort((a, b) => b.gradedAt.compareTo(a.gradedAt));
      return subs;
    } catch (_) {
      return [];
    }
  }

  Future<List<StudentSubmission>> loadSubmissionsForExam(String examId) async {
    final all = await loadAllSubmissions();
    return all.where((s) => s.examId == examId).toList();
  }

  Future<void> saveSubmission(StudentSubmission submission) async {
    final all = await loadAllSubmissions();
    final index = all.indexWhere((s) => s.id == submission.id);
    final isNew = index < 0;
    if (index >= 0) {
      all[index] = submission;
    } else {
      all.insert(0, submission);
    }
    await backend.writeTextKey(
      'submissions',
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    if (isNew) {
      await AdminAnalyticsService.instance.logActivity(
        action: 'تصحيح ورقة طالب',
        details:
            'الطالب: ${submission.studentName} — الدرجة: ${submission.score}/${submission.maxScore}',
        gradedPaperDelta: 1,
      );
    }
  }

  Future<void> deleteSubmission(String submissionId) async {
    await deleteSubmissions([submissionId]);
  }

  Future<void> deleteSubmissions(List<String> submissionIds) async {
    if (submissionIds.isEmpty) return;
    final idSet = submissionIds.toSet();
    final all = await loadAllSubmissions();
    final target = all.where((s) => idSet.contains(s.id)).toList();
    for (final s in target) {
      await backend.deleteImage(s.annotatedImagePath);
    }
    all.removeWhere((s) => idSet.contains(s.id));
    await backend.writeTextKey(
      'submissions',
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    if (target.isNotEmpty) {
      await AdminAnalyticsService.instance.logActivity(
        action: 'حذف أوراق مصححة',
        details: 'تم حذف ${target.length} ورقة مصححة',
        gradedPaperDelta: -target.length,
      );
    }
  }

  Future<void> deleteAllSubmissionsForExam(String examId) async {
    final all = await loadAllSubmissions();
    final target = all.where((s) => s.examId == examId).toList();
    for (final s in target) {
      await backend.deleteImage(s.annotatedImagePath);
    }
    all.removeWhere((s) => s.examId == examId);
    await backend.writeTextKey(
      'submissions',
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
  }

  Future<String> saveAnnotatedImage(
    String submissionId,
    Uint8List pngBytes,
  ) async {
    return backend.saveImageBytes(submissionId, pngBytes);
  }

  Future<Uint8List?> loadAnnotatedImageBytes(String? pathOrKey) async {
    return backend.readImageBytes(pathOrKey);
  }
}
