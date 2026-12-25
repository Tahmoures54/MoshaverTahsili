import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/assessment_question.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'package:moshaver_tahsili/education/learning_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory_secure_local_cipher.dart';

AssessmentQuestion question({String prompt = 'حاصل ۲ + ۲ چیست؟'}) {
  return AssessmentQuestion.fromMap({
    'id': 'math-q1',
    'grade': 'چهارم',
    'subject': 'ریاضی',
    'chapter': 'اعداد',
    'topic': 'جمع',
    'difficulty': 'آسان',
    'prompt': prompt,
    'options': ['۳', '۴', '۵'],
    'correctIndex': 1,
    'explanation': 'با شمردن دو واحد پس از ۲ به ۴ می‌رسیم.',
    'source': 'تألیف گروه آموزشی',
    'tags': ['جمع', 'اعداد'],
    'updatedAt': '2026-12-02T08:00:00Z',
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EducationStore.secureCipherOverride = MemorySecureLocalCipher();
  });

  test('validates question content and keeps detached immutable values', () {
    final item = question();
    expect(item.options, ['۳', '۴', '۵']);
    expect(item.correctIndex, 1);
    expect(() => item.options.add('۶'), throwsUnsupportedError);
    expect(
      () => AssessmentQuestion.fromMap({...item.toMap(), 'correctIndex': 9}),
      throwsFormatException,
    );
    expect(
      () => AssessmentQuestion.fromMap({
        ...item.toMap(),
        'options': ['درست', ' '],
      }),
      throwsFormatException,
    );
  });

  test('reports answer accuracy separately from quiz coverage', () {
    final first = question().toMap();
    final second = {
      ...question().toMap(),
      'id': 'math-q2',
      'topic': 'تفریق',
    };

    final partial = scoreQuiz(
      questions: [first, second],
      answers: {'math-q1': 1},
    );

    expect(partial.correctCount, 1);
    expect(partial.answeredCount, 1);
    expect(partial.questionCount, 2);
    expect(partial.percentage, 100);
    expect(partial.coveragePercentage, 50);

    final empty = scoreQuiz(
      questions: [first, second],
      answers: const {},
    );
    expect(empty.percentage, isNull);
    expect(empty.coveragePercentage, 0);
  });

  test('stores questions and attempts encrypted and reopens them', () async {
    final store = await EducationStore.open();
    await store.saveAssessmentQuestion(question());
    await store.saveAssessmentAttempt({
      'id': 'attempt-1',
      'createdAt': '2026-12-02T08:05:00Z',
      'grade': 'چهارم',
      'subject': 'ریاضی',
      'questionIds': ['math-q1'],
      'answers': {'math-q1': 1},
      'percentage': 100,
    });

    final rawQuestion = store.prefs.getString('edu.question.bank');
    final rawAttempt = store.prefs.getString('edu.assessment.attempts');
    expect(rawQuestion, startsWith(EducationStore.encryptedPrefix));
    expect(rawAttempt, startsWith(EducationStore.encryptedPrefix));

    final reopened = await EducationStore.open(preferences: store.prefs);
    expect(reopened.assessmentQuestions.single.prompt, 'حاصل ۲ + ۲ چیست؟');
    expect(reopened.assessmentAttempts.single['percentage'], 100);
  });

  test(
    'updates a question by ID and removes it without touching wallet',
    () async {
      final store = await EducationStore.open();
      await store.saveAssessmentQuestion(question());
      await store.saveAssessmentQuestion(question(prompt: '۲ + ۲ چند می‌شود؟'));

      expect(store.assessmentQuestions, hasLength(1));
      expect(store.assessmentQuestions.single.prompt, '۲ + ۲ چند می‌شود؟');

      final creditsBefore = store.credits;
      await store.deleteAssessmentQuestion('math-q1');
      expect(store.assessmentQuestions, isEmpty);
      expect(store.credits, creditsBefore);
    },
  );

  test(
    'question bank and attempts survive backup round-trip, wallet does not',
    () async {
      final source = await EducationStore.open();
      await source.saveAssessmentQuestion(question());
      await source.saveAssessmentAttempt({
        'id': 'attempt-backup',
        'createdAt': '2026-12-02T08:10:00Z',
        'grade': 'چهارم',
        'subject': 'ریاضی',
        'questionIds': ['math-q1'],
        'questionSnapshots': [question().toMap()],
        'answers': {'math-q1': 0},
        'percentage': 0,
      });
      final backup = await source.exportBackup();

      final destination = await EducationStore.open();
      await destination.importBackup(backup);

      expect(destination.assessmentQuestions.single.id, 'math-q1');
      expect(destination.assessmentAttempts.single['id'], 'attempt-backup');
      final restoredSnapshots =
          destination.assessmentAttempts.single['questionSnapshots'] as List;
      expect(restoredSnapshots.single['prompt'], 'حاصل ۲ + ۲ چیست؟');
      expect(destination.credits, 5);
    },
  );

  test('backup validation rejects malformed assessment questions', () {
    final raw =
        '{"app":"simorgh","format":1,"data":{"edu.question.bank":['
        '{"id":"bad","subject":"ریاضی","prompt":"سؤال",'
        '"options":["الف"],"correctIndex":0}]}}';
    expect(
      () => WorkspaceBackup.decode(raw),
      throwsA(isA<BackupFormatException>()),
    );
  });
}
