import 'dart:math' show Random;

import 'package:flutter/material.dart';

import 'assessment_question.dart';
import 'education_store.dart';
import 'learning_engine.dart';
import 'ui.dart';

int _quizIdSequence = 0;
String _quizId(String prefix) {
  _quizIdSequence++;
  return prefix +
      '-' +
      DateTime.now().microsecondsSinceEpoch.toString() +
      '-' +
      _quizIdSequence.toString();
}

/// Student-facing offline quiz flow. No network or AI credits are used.
class OfflineQuizPage extends StatefulWidget {
  const OfflineQuizPage({super.key, required this.store});
  final EducationStore store;

  @override
  State<OfflineQuizPage> createState() => _OfflineQuizPageState();
}

class _OfflineQuizPageState extends State<OfflineQuizPage> {
  String _subject = '';
  String _grade = '';
  String _topic = '';
  String _difficulty = 'همه سطح‌ها';
  int _questionCount = 10;
  List<AssessmentQuestion>? _quiz;
  final Map<String, int> _answers = {};
  QuizResult? _result;
  bool _saving = false;

  List<AssessmentQuestion> get _filtered {
    final values =
        widget.store.assessmentQuestions
            .where(
              (q) =>
                  (_subject.isEmpty || q.subject == _subject) &&
                  (_grade.isEmpty || q.grade == _grade) &&
                  (_topic.isEmpty || q.topic == _topic) &&
                  (_difficulty == 'همه سطح‌ها' || q.difficulty == _difficulty),
            )
            .toList()
          ..sort((a, b) {
            final subject = a.subject.compareTo(b.subject);
            if (subject != 0) return subject;
            final topic = a.topic.compareTo(b.topic);
            return topic != 0 ? topic : a.id.compareTo(b.id);
          });
    return values;
  }

  List<String> get _topics =>
      widget.store.assessmentQuestions
          .where(
            (q) =>
                (_grade.isEmpty || q.grade == _grade) &&
                (_subject.isEmpty || q.subject == _subject),
          )
          .map((q) => q.topic)
          .where((v) => v.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  List<String> get _grades =>
      widget.store.assessmentQuestions
          .map((q) => q.grade)
          .where((v) => v.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  List<String> get _subjects =>
      widget.store.assessmentQuestions
          .where((q) => _grade.isEmpty || q.grade == _grade)
          .map((q) => q.subject)
          .toSet()
          .toList()
        ..sort();

  Future<void> _addQuestion() async {
    if (_saving || _quiz != null) return;
    final question = await showDialog<AssessmentQuestion>(
      context: context,
      builder: (_) => const _QuestionEditorDialog(),
    );
    if (question == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.store.saveAssessmentQuestion(question);
      if (mounted) {
        setState(() {
          _grade = question.grade;
          _subject = question.subject;
        });
        showMessage(context, 'سؤال به بانک آفلاین اضافه شد.');
      }
    } on Object catch (error) {
      if (mounted) showMessage(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _start() {
    if (_saving || _quiz != null) return;
    final available = _filtered;
    if (available.isEmpty) return;
    final randomized = List<AssessmentQuestion>.of(available)
      ..shuffle(Random.secure());
    final count = _questionCount < available.length
        ? _questionCount
        : available.length;
    setState(() {
      _quiz = randomized.take(count).toList(growable: false);
      _answers.clear();
      _result = null;
    });
  }

  Future<void> _submit() async {
    final questions = _quiz;
    if (questions == null || _result != null || _saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ثبت نهایی آزمون؟'),
        content: Text(
          'به ' +
              faNumber(_answers.length) +
              ' سؤال از ' +
              faNumber(questions.length) +
              ' سؤال پاسخ داده‌ای.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('بازگشت'),
          ),
          FilledButton(
            key: const Key('confirm_submit_quiz'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ثبت و مشاهده نتیجه'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      final result = scoreQuiz(
        questions: questions.map((q) => q.toMap()).toList(),
        answers: Map<String, int>.unmodifiable(_answers),
      );
      await widget.store.saveAssessmentAttempt({
        'id': _quizId('assessment'),
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'grade': questions.map((q) => q.grade).toSet().length == 1
            ? questions.first.grade
            : 'چند پایه',
        'subject': questions.map((q) => q.subject).toSet().length == 1
            ? questions.first.subject
            : 'چند درس',
        'questionIds': questions.map((q) => q.id).toList(),
        // Keep an immutable content snapshot so later bank edits or deletion
        // cannot rewrite the learner's historical attempt evidence.
        'questionSnapshots': questions.map((q) => q.toMap()).toList(),
        'answers': Map<String, int>.from(_answers),
        'percentage': result.percentage,
        'accuracyPercentage': result.percentage,
        'coveragePercentage': result.coveragePercentage,
        'answeredCount': result.answeredCount,
        'correctCount': result.correctCount,
        'questionCount': result.questionCount,
        'missedQuestionIds': result.missedQuestionIds,
        'topicAccuracy': result.topicAccuracy,
      });
      if (mounted) setState(() => _result = result);
    } on Object catch (error) {
      if (mounted) showMessage(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _exit() {
    if (_saving) return;
    setState(() {
      _quiz = null;
      _result = null;
      _answers.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final quiz = _quiz;
    if (quiz != null) {
      final result = _result;
      if (result != null) {
        return _QuizResultView(
          questions: quiz,
          answers: _answers,
          result: result,
          onRetryMissed: result.missedQuestionIds.isEmpty
              ? null
              : () => setState(() {
                  final missed = result.missedQuestionIds.toSet();
                  _quiz = quiz
                      .where((q) => missed.contains(q.id))
                      .toList(growable: false);
                  _answers.clear();
                  _result = null;
                }),
          onDone: _exit,
        );
      }
      return _QuizRunnerView(
        questions: quiz,
        answers: _answers,
        saving: _saving,
        onAnswer: (id, index) => setState(() => _answers[id] = index),
        onSubmit: _submit,
        onExit: _exit,
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('آزمون آفلاین سیمرغ')),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final all = widget.store.assessmentQuestions;
              final questions = _filtered;
              final attempts = widget.store.assessmentAttempts;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  const NoticeCard(
                    text:
                        'آزمون‌ها روی همین گوشی اجرا می‌شوند و به اینترنت یا '
                        'اعتبار AI نیاز ندارند. سؤال‌ها باید منبع معتبر یا '
                        'پدیدآورنده مشخص داشته باشند.',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'بانک سؤال من',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            faNumber(all.length) +
                                ' سؤال · ' +
                                faNumber(questions.length) +
                                ' سؤال در فیلتر فعلی',
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            key: const Key('quiz_grade_filter'),
                            value: _grade,
                            decoration: const InputDecoration(
                              labelText: 'پایه تحصیلی',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('همه پایه‌ها'),
                              ),
                              for (final grade in _grades)
                                DropdownMenuItem(
                                  value: grade,
                                  child: Text(grade),
                                ),
                            ],
                            onChanged: (value) => setState(() {
                              _grade = value ?? '';
                              if (!_subjects.contains(_subject)) _subject = '';
                              if (!_topics.contains(_topic)) _topic = '';
                            }),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: const Key('quiz_subject_filter'),
                            value: _subject,
                            decoration: const InputDecoration(
                              labelText: 'فیلتر درس',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('همه درس‌ها'),
                              ),
                              for (final subject in _subjects)
                                DropdownMenuItem(
                                  value: subject,
                                  child: Text(subject),
                                ),
                            ],
                            onChanged: (value) => setState(() {
                              _subject = value ?? '';
                              if (!_topics.contains(_topic)) _topic = '';
                            }),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: const Key('quiz_topic_filter'),
                            value: _topic,
                            decoration: const InputDecoration(
                              labelText: 'فصل یا مبحث',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('همه مباحث'),
                              ),
                              for (final topic in _topics)
                                DropdownMenuItem(
                                  value: topic,
                                  child: Text(topic),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _topic = value ?? ''),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: const Key('quiz_difficulty_filter'),
                            value: _difficulty,
                            decoration: const InputDecoration(
                              labelText: 'سطح دشواری',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'همه سطح‌ها',
                                child: Text('ترکیبی'),
                              ),
                              DropdownMenuItem(
                                value: 'آسان',
                                child: Text('آسان'),
                              ),
                              DropdownMenuItem(
                                value: 'متوسط',
                                child: Text('متوسط'),
                              ),
                              DropdownMenuItem(
                                value: 'دشوار',
                                child: Text('دشوار'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _difficulty = value ?? 'همه سطح‌ها',
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<int>(
                            key: const Key('quiz_question_count'),
                            value: _questionCount,
                            decoration: const InputDecoration(
                              labelText: 'تعداد سؤال',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final count in [5, 10, 15, 20])
                                DropdownMenuItem(
                                  value: count,
                                  child: Text(faNumber(count) + ' سؤال'),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _questionCount = value ?? 10),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            key: const Key('start_quiz_button'),
                            onPressed: questions.isEmpty || _saving
                                ? null
                                : _start,
                            icon: const Icon(Icons.play_arrow),
                            label: Text(
                              'شروع آزمون (' +
                                  faNumber(
                                    questions.length < _questionCount
                                        ? questions.length
                                        : _questionCount,
                                  ) +
                                  ' سؤال)',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('add_question_button'),
                            onPressed: _saving ? null : _addQuestion,
                            icon: const Icon(Icons.add),
                            label: const Text('افزودن سؤال تألیفی'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (questions.isEmpty)
                    const EmptyState(
                      title: 'بانک سؤال هنوز خالی است',
                      subtitle:
                          'سؤال‌های تألیفی یا دارای مجوز را همراه منبع اضافه کن. '
                          'محتوای آماده بدون بررسی و مجوز به برنامه افزوده نمی‌شود.',
                      icon: Icons.quiz_outlined,
                    )
                  else ...[
                    const SimorghSectionTitle(title: 'سؤال‌های موجود'),
                    for (final q in questions)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.help_outline),
                          title: Text(
                            q.prompt,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              q.subject,
                              if (q.topic.isNotEmpty) q.topic,
                            ].join(' · '),
                          ),
                        ),
                      ),
                  ],
                  if (attempts.isNotEmpty) ...[
                    const SimorghSectionTitle(
                      title: 'تاریخچه آزمون‌ها',
                      subtitle: 'نتایج ثبت‌شده روی همین دستگاه',
                    ),
                    for (final attempt in attempts.take(10))
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.history),
                          title: Text(
                            'آزمون ' + (attempt['subject']?.toString() ?? ''),
                          ),
                          subtitle: Text(
                            faNumber(attempt['answeredCount'] ?? 0) +
                                ' پاسخ از ' +
                                faNumber(attempt['questionCount'] ?? 0) +
                                ' سؤال',
                          ),
                          trailing: Text(
                            attempt['percentage'] is num
                                ? faNumber(
                                        (attempt['percentage'] as num)
                                            .toStringAsFixed(0),
                                      ) +
                                      '٪'
                                : 'بدون درصد',
                          ),
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _QuizRunnerView extends StatefulWidget {
  const _QuizRunnerView({
    required this.questions,
    required this.answers,
    required this.saving,
    required this.onAnswer,
    required this.onSubmit,
    required this.onExit,
  });
  final List<AssessmentQuestion> questions;
  final Map<String, int> answers;
  final bool saving;
  final void Function(String, int) onAnswer;
  final VoidCallback onSubmit;
  final VoidCallback onExit;

  @override
  State<_QuizRunnerView> createState() => _QuizRunnerViewState();
}

class _QuizRunnerViewState extends State<_QuizRunnerView> {
  int _index = 0;
  final Set<String> _flaggedQuestionIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final q = widget.questions[_index];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('در حال آزمون'),
          leading: IconButton(
            tooltip: 'خروج از آزمون',
            onPressed: widget.saving ? null : widget.onExit,
            icon: const Icon(Icons.close),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'سؤال ' +
                        faNumber(_index + 1) +
                        ' از ' +
                        faNumber(widget.questions.length),
                  ),
                  Text(faNumber(widget.answers.length) + ' پاسخ داده‌شده'),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (_index + 1) / widget.questions.length,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < widget.questions.length; i++)
                    ChoiceChip(
                      key: Key('quiz_question_jump_$i'),
                      label: Text(faNumber(i + 1)),
                      selected: _index == i,
                      avatar:
                          _flaggedQuestionIds.contains(widget.questions[i].id)
                          ? const Icon(Icons.flag, size: 16)
                          : widget.answers.containsKey(widget.questions[i].id)
                          ? const Icon(Icons.check, size: 16)
                          : null,
                      onSelected: widget.saving
                          ? null
                          : (_) => setState(() => _index = i),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        q.subject + (q.topic.isEmpty ? '' : ' · ' + q.topic),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              q.prompt,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            key: Key('flag_question_' + q.id),
                            tooltip: _flaggedQuestionIds.contains(q.id)
                                ? 'حذف علامت بازبینی'
                                : 'علامت‌گذاری برای بازبینی',
                            onPressed: widget.saving
                                ? null
                                : () => setState(() {
                                    if (!_flaggedQuestionIds.add(q.id)) {
                                      _flaggedQuestionIds.remove(q.id);
                                    }
                                  }),
                            icon: Icon(
                              _flaggedQuestionIds.contains(q.id)
                                  ? Icons.flag
                                  : Icons.outlined_flag,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < q.options.length; i++)
                        RadioListTile<int>(
                          key: Key('answer_' + q.id + '_' + i.toString()),
                          value: i,
                          groupValue: widget.answers[q.id],
                          onChanged: widget.saving
                              ? null
                              : (value) {
                                  if (value != null)
                                    widget.onAnswer(q.id, value);
                                },
                          title: Text(q.options[i]),
                        ),
                      if (q.source.isNotEmpty)
                        Text(
                          'منبع: ' + q.source,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _index == 0
                        ? null
                        : () => setState(() => _index--),
                    child: const Text('قبلی'),
                  ),
                  const Spacer(),
                  if (_index < widget.questions.length - 1)
                    FilledButton(
                      onPressed: () => setState(() => _index++),
                      child: const Text('بعدی'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('submit_quiz_button'),
                onPressed: widget.saving ? null : widget.onSubmit,
                child: const Text('بازبینی و ثبت نهایی'),
              ),
              if (widget.answers.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'می‌توانی سؤال‌ها را بی‌پاسخ بگذاری؛ پوشش آزمون در نتیجه نمایش داده می‌شود.',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizResultView extends StatelessWidget {
  const _QuizResultView({
    required this.questions,
    required this.answers,
    required this.result,
    required this.onRetryMissed,
    required this.onDone,
  });
  final List<AssessmentQuestion> questions;
  final Map<String, int> answers;
  final QuizResult result;
  final VoidCallback? onRetryMissed;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final percentage = result.percentage;
    final coveragePercentage = result.coveragePercentage;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('نتیجه آزمون')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      percentage == null
                          ? 'نتیجه قابل محاسبه نیست'
                          : faNumber(percentage.toStringAsFixed(1)) + '٪',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const Text('دقت پاسخ‌ها'),
                    const SizedBox(height: 6),
                    Text(
                      'پوشش آزمون: ' +
                          (coveragePercentage == null
                              ? '—'
                              : faNumber(
                                      coveragePercentage.toStringAsFixed(1),
                                    ) +
                                    '٪'),
                    ),
                    Text(
                      faNumber(result.correctCount) +
                          ' پاسخ درست از ' +
                          faNumber(result.answeredCount) +
                          ' پاسخ داده‌شده',
                    ),
                    Text(
                      faNumber(result.questionCount - result.answeredCount) +
                          ' سؤال بی‌پاسخ',
                    ),
                    const Text(
                      'دقت فقط پاسخ‌های داده‌شده را می‌سنجد؛ پوشش نشان می‌دهد '
                      'چه سهمی از کل آزمون پاسخ داده شده است. سؤال بی‌پاسخ '
                      'در دقت غلط محسوب نمی‌شود.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            if (result.topicAccuracy.isNotEmpty) ...[
              const SimorghSectionTitle(title: 'عملکرد بر اساس مبحث'),
              for (final entry in result.topicAccuracy.entries)
                ListTile(
                  title: Text(entry.key),
                  trailing: Text(
                    faNumber((entry.value * 100).toStringAsFixed(0)) + '٪',
                  ),
                ),
            ],
            const SimorghSectionTitle(title: 'مرور پاسخ‌ها'),
            for (var i = 0; i < questions.length; i++)
              _QuestionReviewTile(
                index: i,
                question: questions[i],
                selectedIndex: answers[questions[i].id],
              ),
            if (onRetryMissed != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('retry_missed_quiz_button'),
                onPressed: onRetryMissed,
                icon: const Icon(Icons.refresh),
                label: Text(
                  'آزمون مجدد از ' +
                      faNumber(result.missedQuestionIds.length) +
                      ' سؤال غلط',
                ),
              ),
            ],
            FilledButton(
              key: const Key('finish_quiz_button'),
              onPressed: onDone,
              child: const Text('بازگشت به بانک سؤال'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionReviewTile extends StatelessWidget {
  const _QuestionReviewTile({
    required this.index,
    required this.question,
    required this.selectedIndex,
  });
  final int index;
  final AssessmentQuestion question;
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) {
    final selected = selectedIndex;
    final correct = selected == question.correctIndex;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سؤال ' +
                  faNumber(index + 1) +
                  ' · ' +
                  (correct
                      ? 'درست'
                      : selectedIndex == null
                      ? 'بی‌پاسخ'
                      : 'نیازمند مرور'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: correct
                    ? Colors.green.shade700
                    : Theme.of(context).colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(question.prompt),
            if (selected != null)
              Text('پاسخ تو: ' + question.options[selected]),
            Text('پاسخ درست: ' + question.options[question.correctIndex]),
            if (question.explanation.isNotEmpty)
              Text('توضیح: ' + question.explanation),
            if (question.source.isNotEmpty) Text('منبع: ' + question.source),
          ],
        ),
      ),
    );
  }
}

class _QuestionEditorDialog extends StatefulWidget {
  const _QuestionEditorDialog();

  @override
  State<_QuestionEditorDialog> createState() => _QuestionEditorDialogState();
}

class _QuestionEditorDialogState extends State<_QuestionEditorDialog> {
  final _form = GlobalKey<FormState>();
  final _grade = TextEditingController();
  final _subject = TextEditingController();
  final _chapter = TextEditingController();
  final _topic = TextEditingController();
  final _prompt = TextEditingController();
  final _explanation = TextEditingController();
  final _source = TextEditingController(text: 'تألیف شخصی');
  final _options = List.generate(4, (_) => TextEditingController());
  int _correct = 0;
  String _difficulty = 'متوسط';

  @override
  void dispose() {
    for (final c in [
      _grade,
      _subject,
      _chapter,
      _topic,
      _prompt,
      _explanation,
      _source,
      ..._options,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'این فیلد الزامی است.' : null;

  void _save() {
    if (_form.currentState?.validate() != true) return;
    final question = AssessmentQuestion.fromMap({
      'id': _quizId('question'),
      'grade': _grade.text.trim(),
      'subject': _subject.text.trim(),
      'chapter': _chapter.text.trim(),
      'topic': _topic.text.trim(),
      'difficulty': _difficulty,
      'prompt': _prompt.text.trim(),
      'options': _options.map((c) => c.text.trim()).toList(),
      'correctIndex': _correct,
      'explanation': _explanation.text.trim(),
      'source': _source.text.trim(),
      'tags': <String>[],
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
    Navigator.of(context).pop(question);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: const Text('افزودن سؤال به بانک آفلاین'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('question_grade'),
                  controller: _grade,
                  decoration: const InputDecoration(labelText: 'پایه تحصیلی'),
                  validator: _required,
                ),
                TextFormField(
                  key: const Key('question_subject'),
                  controller: _subject,
                  decoration: const InputDecoration(labelText: 'درس'),
                  validator: _required,
                ),
                TextFormField(
                  controller: _chapter,
                  decoration: const InputDecoration(labelText: 'فصل (اختیاری)'),
                ),
                TextFormField(
                  controller: _topic,
                  decoration: const InputDecoration(
                    labelText: 'مبحث (اختیاری)',
                  ),
                ),
                DropdownButtonFormField<String>(
                  value: _difficulty,
                  decoration: const InputDecoration(labelText: 'دشواری'),
                  items: const [
                    DropdownMenuItem(value: 'آسان', child: Text('آسان')),
                    DropdownMenuItem(value: 'متوسط', child: Text('متوسط')),
                    DropdownMenuItem(value: 'دشوار', child: Text('دشوار')),
                  ],
                  onChanged: (value) =>
                      setState(() => _difficulty = value ?? 'متوسط'),
                ),
                TextFormField(
                  key: const Key('question_prompt'),
                  controller: _prompt,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'متن سؤال'),
                  validator: _required,
                ),
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text('گزینه‌ها و پاسخ صحیح'),
                ),
                for (var i = 0; i < _options.length; i++)
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: Key('question_option_' + i.toString()),
                          controller: _options[i],
                          decoration: InputDecoration(
                            labelText: 'گزینه ' + faNumber(i + 1),
                          ),
                          validator: _required,
                        ),
                      ),
                      Radio<int>(
                        value: i,
                        groupValue: _correct,
                        onChanged: (value) =>
                            setState(() => _correct = value ?? 0),
                      ),
                      const Text('صحیح'),
                    ],
                  ),
                TextFormField(
                  controller: _explanation,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'توضیح پاسخ (اختیاری)',
                  ),
                ),
                TextFormField(
                  key: const Key('question_source'),
                  controller: _source,
                  decoration: const InputDecoration(
                    labelText: 'منبع یا پدیدآورنده',
                  ),
                  validator: _required,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          key: const Key('save_question_button'),
          onPressed: _save,
          child: const Text('ذخیره سؤال'),
        ),
      ],
    ),
  );
}
