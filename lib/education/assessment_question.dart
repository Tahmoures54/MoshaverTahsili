/// A validated, portable multiple-choice question for Simorgh's offline bank.
class AssessmentQuestion {
  const AssessmentQuestion({
    required this.id,
    required this.grade,
    required this.subject,
    required this.chapter,
    required this.topic,
    required this.difficulty,
    required this.prompt,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    required this.source,
    required this.tags,
    required this.updatedAt,
  });

  final String id;
  final String grade;
  final String subject;
  final String chapter;
  final String topic;
  final String difficulty;
  final String prompt;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String source;
  final List<String> tags;
  final String updatedAt;

  static const maxIdLength = 160;
  static const maxPromptLength = 4000;
  static const maxExplanationLength = 8000;
  static const maxMetadataLength = 120;
  static const maxTags = 20;

  factory AssessmentQuestion.fromMap(Map<String, dynamic> value) {
    String requiredText(String key, int maxLength) {
      final item = value[key];
      if (item is! String || item.trim().isEmpty || item.length > maxLength) {
        throw FormatException('فیلد $key برای سؤال معتبر نیست.');
      }
      return item.trim();
    }

    String optionalText(String key, int maxLength) {
      final item = value[key];
      if (item == null) return '';
      if (item is! String || item.length > maxLength) {
        throw FormatException('فیلد $key برای سؤال معتبر نیست.');
      }
      return item.trim();
    }

    final rawOptions = value['options'];
    if (rawOptions is! List || rawOptions.length < 2 || rawOptions.length > 8) {
      throw const FormatException('هر سؤال باید بین ۲ تا ۸ گزینه داشته باشد.');
    }
    final options = <String>[];
    for (final option in rawOptions) {
      if (option is! String || option.trim().isEmpty || option.length > 500) {
        throw const FormatException('متن گزینه‌های سؤال معتبر نیست.');
      }
      options.add(option.trim());
    }
    final correctIndex = value['correctIndex'];
    if (correctIndex is! int ||
        correctIndex < 0 ||
        correctIndex >= options.length) {
      throw const FormatException('پاسخ صحیح سؤال معتبر نیست.');
    }

    final rawTags = value['tags'];
    if (rawTags != null && (rawTags is! List || rawTags.length > maxTags)) {
      throw const FormatException('برچسب‌های سؤال معتبر نیستند.');
    }
    final tags = <String>[];
    for (final tag in (rawTags as List? ?? const [])) {
      if (tag is! String ||
          tag.trim().isEmpty ||
          tag.length > maxMetadataLength) {
        throw const FormatException('یکی از برچسب‌های سؤال معتبر نیست.');
      }
      final normalized = tag.trim();
      if (!tags.contains(normalized)) tags.add(normalized);
    }

    final updatedAt = optionalText('updatedAt', 40);
    if (updatedAt.isNotEmpty && DateTime.tryParse(updatedAt) == null) {
      throw const FormatException('زمان به‌روزرسانی سؤال معتبر نیست.');
    }

    return AssessmentQuestion(
      id: requiredText('id', maxIdLength),
      grade: optionalText('grade', maxMetadataLength),
      subject: requiredText('subject', maxMetadataLength),
      chapter: optionalText('chapter', maxMetadataLength),
      topic: optionalText('topic', maxMetadataLength),
      difficulty: optionalText('difficulty', 40),
      prompt: requiredText('prompt', maxPromptLength),
      options: List.unmodifiable(options),
      correctIndex: correctIndex,
      explanation: optionalText('explanation', maxExplanationLength),
      source: optionalText('source', 500),
      tags: List.unmodifiable(tags),
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'grade': grade,
    'subject': subject,
    'chapter': chapter,
    'topic': topic,
    'difficulty': difficulty,
    'prompt': prompt,
    'options': options,
    'correctIndex': correctIndex,
    'explanation': explanation,
    'source': source,
    'tags': tags,
    'updatedAt': updatedAt,
  };
}
