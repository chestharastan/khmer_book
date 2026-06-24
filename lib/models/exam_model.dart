class ExamModel {
  final String title;
  final String bookName;
  final DateTime createdAt;
  final List<McqQuestion> mcq;
  final List<FillBlankQuestion> fillBlank;
  final List<MatchingPair> matching;
  final List<ShortAnswerQuestion> shortAnswer;

  ExamModel({
    required this.title,
    required this.bookName,
    required this.createdAt,
    required this.mcq,
    required this.fillBlank,
    required this.matching,
    required this.shortAnswer,
  });

  factory ExamModel.fromJson(Map<String, dynamic> json, String bookName) {
    final matchingRaw = json['matching'];
    List pairs = [];
    if (matchingRaw is Map) {
      pairs = matchingRaw['pairs'] as List? ?? [];
    } else if (matchingRaw is List) {
      pairs = matchingRaw;
    }
    return ExamModel(
      title: json['title'] ?? 'Exam',
      bookName: bookName,
      createdAt: DateTime.now(),
      mcq: (json['mcq'] as List? ?? []).map((e) => McqQuestion.fromJson(e)).toList(),
      fillBlank: (json['fill_blank'] as List? ?? []).map((e) => FillBlankQuestion.fromJson(e)).toList(),
      matching: pairs.map((e) => MatchingPair.fromJson(e)).toList(),
      shortAnswer: (json['short_answer'] as List? ?? []).map((e) => ShortAnswerQuestion.fromJson(e)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'bookName': bookName,
    'createdAt': createdAt.toIso8601String(),
    'mcq': mcq.map((e) => e.toJson()).toList(),
    'fill_blank': fillBlank.map((e) => e.toJson()).toList(),
    'matching': {'pairs': matching.map((e) => e.toJson()).toList()},
    'short_answer': shortAnswer.map((e) => e.toJson()).toList(),
  };
}

class McqQuestion {
  final String question;
  final List<String> options;
  final String answer;

  McqQuestion({required this.question, required this.options, required this.answer});

  factory McqQuestion.fromJson(Map<String, dynamic> j) => McqQuestion(
    question: j['question'] ?? '',
    options: List<String>.from(j['options'] ?? []),
    answer: j['answer'] ?? '',
  );

  Map<String, dynamic> toJson() => {'question': question, 'options': options, 'answer': answer};
}

class FillBlankQuestion {
  final String question;
  final List<String> answers;

  FillBlankQuestion({required this.question, required this.answers});

  factory FillBlankQuestion.fromJson(Map<String, dynamic> j) => FillBlankQuestion(
    question: j['question'] ?? '',
    answers: List<String>.from(j['answers'] ?? []),
  );

  Map<String, dynamic> toJson() => {'question': question, 'answers': answers};
}

class MatchingPair {
  final String left;
  final String right;

  MatchingPair({required this.left, required this.right});

  factory MatchingPair.fromJson(Map<String, dynamic> j) =>
      MatchingPair(left: j['left'] ?? '', right: j['right'] ?? '');

  Map<String, dynamic> toJson() => {'left': left, 'right': right};
}

class ShortAnswerQuestion {
  final String question;
  final String sampleAnswer;

  ShortAnswerQuestion({required this.question, required this.sampleAnswer});

  factory ShortAnswerQuestion.fromJson(Map<String, dynamic> j) => ShortAnswerQuestion(
    question: j['question'] ?? '',
    sampleAnswer: j['sample_answer'] ?? '',
  );

  Map<String, dynamic> toJson() => {'question': question, 'sample_answer': sampleAnswer};
}
