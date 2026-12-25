import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/assessment_question.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'package:moshaver_tahsili/education/offline_quiz_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory_secure_local_cipher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EducationStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    EducationStore.secureCipherOverride = MemorySecureLocalCipher();
  });

  Future<EducationStore> openStore(WidgetTester tester) async {
    final opened = await tester.runAsync(() => EducationStore.open());
    if (opened == null) throw StateError('EducationStore did not open.');
    opened.resetWriteQueueForTesting();
    return opened;
  }

  AssessmentQuestion question({
    required String id,
    required String subject,
    String difficulty = 'آسان',
    String prompt = 'حاصل ۲ + ۲ چیست؟',
  }) {
    return AssessmentQuestion.fromMap({
      'id': id,
      'grade': 'هفتم',
      'subject': subject,
      'chapter': 'مواد',
      'topic': 'ویژگی‌ها',
      'difficulty': difficulty,
      'prompt': prompt,
      'options': ['۳', '۴', '۵', '۶'],
      'correctIndex': 1,
      'explanation': 'چهار پاسخ درست است.',
      'source': 'تألیف شخصی',
      'tags': <String>[],
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> pumpQuizUi(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> startQuiz(WidgetTester tester, String subject) async {
    await tester.pumpWidget(MaterialApp(home: OfflineQuizPage(store: store)));
    await tester.tap(find.byKey(const Key('quiz_subject_filter')));
    await pumpQuizUi(tester);
    await tester.tap(find.text(subject).last);
    await pumpQuizUi(tester);
    await tester.tap(find.byKey(const Key('start_quiz_button')));
    await pumpQuizUi(tester);
  }

  testWidgets(
    'completes an offline quiz and preserves its question snapshot',
    (tester) async {
      store = await openStore(tester);
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const questionId = 'q-offline-complete';
      await store.saveAssessmentQuestion(
        question(id: questionId, subject: 'ریاضی'),
      );

      await startQuiz(tester, 'ریاضی');
      expect(find.text('حاصل ۲ + ۲ چیست؟'), findsOneWidget);

      await tester.tap(find.byKey(const Key('answer_q-offline-complete_1')));
      await pumpQuizUi(tester);

      await tester.tap(find.text('بازبینی و ثبت نهایی'));
      await pumpQuizUi(tester);
      expect(find.text('ثبت نهایی آزمون؟'), findsOneWidget);
      await tester.tap(find.text('ثبت و مشاهده نتیجه'));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );
      expect(find.text('ثبت نهایی آزمون؟'), findsNothing);

      expect(find.text('نتیجه آزمون'), findsOneWidget);
      expect(find.text('۱ پاسخ درست از ۱ پاسخ داده‌شده'), findsOneWidget);
      expect(store.assessmentAttempts, hasLength(1));
      expect(store.assessmentAttempts.single['percentage'], 100);
      expect(store.assessmentAttempts.single['correctCount'], 1);

      final snapshots =
          store.assessmentAttempts.single['questionSnapshots'] as List;
      expect(snapshots.single['prompt'], 'حاصل ۲ + ۲ چیست؟');
      expect(snapshots.single['options'], ['۳', '۴', '۵', '۶']);

      // Historical evidence remains readable after the bank item is removed.
      await store.deleteAssessmentQuestion(questionId);
      expect(store.assessmentQuestions, isEmpty);
      expect(
        (store.assessmentAttempts.single['questionSnapshots'] as List)
            .single['prompt'],
        'حاصل ۲ + ۲ چیست؟',
      );
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );

  testWidgets(
    'allows submitting unanswered questions with zero coverage',
    (tester) async {
      store = await openStore(tester);
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await store.saveAssessmentQuestion(
        question(id: 'q-empty-submit', subject: 'علوم'),
      );

      await startQuiz(tester, 'علوم');

      final submitButtonFinder = find.byKey(
        const Key('submit_quiz_button'),
      );
      final submitButton = tester.widget<OutlinedButton>(
        submitButtonFinder,
      );
      expect(submitButton.onPressed, isNotNull);
      expect(
        find.text(
          'می‌توانی سؤال‌ها را بی‌پاسخ بگذاری؛ پوشش آزمون در نتیجه نمایش داده می‌شود.',
        ),
        findsOneWidget,
      );

      await tester.tap(submitButtonFinder);
      await pumpQuizUi(tester);
      await tester.tap(find.byKey(const Key('confirm_submit_quiz')));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );

      expect(find.text('نتیجه قابل محاسبه نیست'), findsOneWidget);
      expect(find.text('پوشش آزمون: ۰٪'), findsOneWidget);
      expect(store.assessmentAttempts, hasLength(1));
      expect(store.assessmentAttempts.single['percentage'], isNull);
      expect(store.assessmentAttempts.single['coveragePercentage'], 0);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );

  testWidgets(
    'filters by difficulty and exposes numbered question navigation',
    (tester) async {
      store = await openStore(tester);
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await store.saveAssessmentQuestion(
        question(
          id: 'q-easy',
          subject: 'ریاضی',
          difficulty: 'آسان',
          prompt: 'سؤال آسان',
        ),
      );
      await store.saveAssessmentQuestion(
        question(
          id: 'q-hard',
          subject: 'ریاضی',
          difficulty: 'دشوار',
          prompt: 'سؤال دشوار',
        ),
      );

      await tester.pumpWidget(MaterialApp(home: OfflineQuizPage(store: store)));
      await tester.tap(find.byKey(const Key('quiz_difficulty_filter')));
      await pumpQuizUi(tester);
      await tester.tap(find.text('دشوار').last);
      await pumpQuizUi(tester);

      expect(find.textContaining('۱ سؤال در فیلتر فعلی'), findsOneWidget);
      await tester.tap(find.byKey(const Key('start_quiz_button')));
      await pumpQuizUi(tester);

      expect(find.text('سؤال دشوار'), findsOneWidget);
      expect(find.text('سؤال آسان'), findsNothing);
      expect(find.byKey(const Key('quiz_question_jump_0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
