import 'dart:convert';

enum ChoiceLabelStyle {
  arabic, // أ، ب، ج، د، هـ
  english, // A, B, C, D, E
}

class Exam {
  final String id;
  final String title;
  final String subject;
  final int questionCount; // 10..60
  final int choiceCount; // 4 or 5
  final double pointsPerQuestion;
  final ChoiceLabelStyle labelStyle;
  final bool choicesRightToLeft;

  /// Map of 1-based question index -> 0-based correct choice index (0..choiceCount-1)
  final Map<int, int> answerKey;
  final DateTime createdAt;

  const Exam({
    required this.id,
    required this.title,
    required this.subject,
    required this.questionCount,
    this.choiceCount = 4,
    this.pointsPerQuestion = 1.0,
    this.labelStyle = ChoiceLabelStyle.arabic,
    this.choicesRightToLeft = false,
    required this.answerKey,
    required this.createdAt,
  });

  double get maxScore => questionCount * pointsPerQuestion;

  List<String> get choiceLabels {
    const arabic = ['أ', 'ب', 'ج', 'د', 'هـ'];
    const english = ['A', 'B', 'C', 'D', 'E'];
    final source = labelStyle == ChoiceLabelStyle.arabic ? arabic : english;
    return source.take(choiceCount).toList();
  }

  String labelForChoice(int? choiceIndex) {
    if (choiceIndex == null || choiceIndex < 0 || choiceIndex >= choiceCount) {
      return '-';
    }
    return choiceLabels[choiceIndex];
  }

  Exam copyWith({
    String? id,
    String? title,
    String? subject,
    int? questionCount,
    int? choiceCount,
    double? pointsPerQuestion,
    ChoiceLabelStyle? labelStyle,
    bool? choicesRightToLeft,
    Map<int, int>? answerKey,
    DateTime? createdAt,
  }) {
    return Exam(
      id: id ?? this.id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      questionCount: questionCount ?? this.questionCount,
      choiceCount: choiceCount ?? this.choiceCount,
      pointsPerQuestion: pointsPerQuestion ?? this.pointsPerQuestion,
      labelStyle: labelStyle ?? this.labelStyle,
      choicesRightToLeft: choicesRightToLeft ?? this.choicesRightToLeft,
      answerKey: answerKey ?? Map<int, int>.from(this.answerKey),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subject': subject,
      'questionCount': questionCount,
      'choiceCount': choiceCount,
      'pointsPerQuestion': pointsPerQuestion,
      'labelStyle': labelStyle.name,
      'choicesRightToLeft': choicesRightToLeft,
      'answerKey': answerKey.map((k, v) => MapEntry(k.toString(), v)),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory Exam.fromJson(Map<String, dynamic> json) {
    final rawKey = (json['answerKey'] as Map<String, dynamic>? ?? {});
    return Exam(
      id: json['id'] as String,
      title: json['title'] as String,
      subject: json['subject'] as String? ?? '',
      questionCount: json['questionCount'] as int,
      choiceCount: json['choiceCount'] as int? ?? 4,
      pointsPerQuestion: (json['pointsPerQuestion'] as num?)?.toDouble() ?? 1.0,
      labelStyle: json['labelStyle'] == ChoiceLabelStyle.english.name
          ? ChoiceLabelStyle.english
          : ChoiceLabelStyle.arabic,
      choicesRightToLeft: json['choicesRightToLeft'] as bool? ?? false,
      answerKey: rawKey.map((k, v) => MapEntry(int.parse(k), v as int)),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  String toJsonString() => jsonEncode(toJson());
}
