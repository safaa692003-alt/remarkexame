enum AnswerStatus {
  correct,
  wrong,
  blank,
  multiple,
}

class QuestionResult {
  final int questionNumber; // 1-based
  final int? selectedChoice; // 0-based, null if blank or multiple
  final int? correctChoice; // 0-based
  final AnswerStatus status;
  final List<double> fillRatios; // Darkness ratio 0..1 per choice

  const QuestionResult({
    required this.questionNumber,
    required this.selectedChoice,
    required this.correctChoice,
    required this.status,
    required this.fillRatios,
  });

  bool get isCorrect => status == AnswerStatus.correct;

  QuestionResult copyWith({
    int? selectedChoice,
    bool clearSelectedChoice = false,
    int? correctChoice,
    AnswerStatus? status,
    List<double>? fillRatios,
  }) {
    return QuestionResult(
      questionNumber: questionNumber,
      selectedChoice:
          clearSelectedChoice ? null : (selectedChoice ?? this.selectedChoice),
      correctChoice: correctChoice ?? this.correctChoice,
      status: status ?? this.status,
      fillRatios: fillRatios ?? this.fillRatios,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'questionNumber': questionNumber,
      'selectedChoice': selectedChoice,
      'correctChoice': correctChoice,
      'status': status.name,
      'fillRatios': fillRatios,
    };
  }

  factory QuestionResult.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'blank';
    final status = AnswerStatus.values.firstWhere(
      (e) => e.name == statusName,
      orElse: () => AnswerStatus.blank,
    );
    return QuestionResult(
      questionNumber: json['questionNumber'] as int,
      selectedChoice: json['selectedChoice'] as int?,
      correctChoice: json['correctChoice'] as int?,
      status: status,
      fillRatios: (json['fillRatios'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toDouble())
          .toList(),
    );
  }
}

class StudentSubmission {
  final String id;
  final String examId;
  final String studentName;
  final String studentId;
  final String studentEmail;
  final double score;
  final double maxScore;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final int multipleCount;
  final List<QuestionResult> questionResults;
  final DateTime gradedAt;
  final String? annotatedImagePath;

  const StudentSubmission({
    required this.id,
    required this.examId,
    required this.studentName,
    required this.studentId,
    this.studentEmail = '',
    required this.score,
    required this.maxScore,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.multipleCount,
    required this.questionResults,
    required this.gradedAt,
    this.annotatedImagePath,
  });

  double get percentage => maxScore > 0 ? (score / maxScore) * 100.0 : 0.0;

  StudentSubmission copyWith({
    String? studentName,
    String? studentId,
    String? studentEmail,
    double? score,
    double? maxScore,
    int? correctCount,
    int? wrongCount,
    int? blankCount,
    int? multipleCount,
    List<QuestionResult>? questionResults,
    String? annotatedImagePath,
  }) {
    return StudentSubmission(
      id: id,
      examId: examId,
      studentName: studentName ?? this.studentName,
      studentId: studentId ?? this.studentId,
      studentEmail: studentEmail ?? this.studentEmail,
      score: score ?? this.score,
      maxScore: maxScore ?? this.maxScore,
      correctCount: correctCount ?? this.correctCount,
      wrongCount: wrongCount ?? this.wrongCount,
      blankCount: blankCount ?? this.blankCount,
      multipleCount: multipleCount ?? this.multipleCount,
      questionResults: questionResults ?? this.questionResults,
      gradedAt: gradedAt,
      annotatedImagePath: annotatedImagePath ?? this.annotatedImagePath,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'examId': examId,
      'studentName': studentName,
      'studentId': studentId,
      'studentEmail': studentEmail,
      'score': score,
      'maxScore': maxScore,
      'correctCount': correctCount,
      'wrongCount': wrongCount,
      'blankCount': blankCount,
      'multipleCount': multipleCount,
      'questionResults': questionResults.map((q) => q.toJson()).toList(),
      'gradedAt': gradedAt.toIso8601String(),
      'annotatedImagePath': annotatedImagePath,
    };
  }

  factory StudentSubmission.fromJson(Map<String, dynamic> json) {
    return StudentSubmission(
      id: json['id'] as String,
      examId: json['examId'] as String,
      studentName: json['studentName'] as String? ?? 'طالب بدون اسم',
      studentId: json['studentId'] as String? ?? '',
      studentEmail: json['studentEmail'] as String? ?? '',
      score: (json['score'] as num).toDouble(),
      maxScore: (json['maxScore'] as num).toDouble(),
      correctCount: json['correctCount'] as int? ?? 0,
      wrongCount: json['wrongCount'] as int? ?? 0,
      blankCount: json['blankCount'] as int? ?? 0,
      multipleCount: json['multipleCount'] as int? ?? 0,
      questionResults: (json['questionResults'] as List<dynamic>? ?? [])
          .map((e) => QuestionResult.fromJson(e as Map<String, dynamic>))
          .toList(),
      gradedAt: DateTime.tryParse(json['gradedAt'] as String? ?? '') ??
          DateTime.now(),
      annotatedImagePath: json['annotatedImagePath'] as String?,
    );
  }
}
