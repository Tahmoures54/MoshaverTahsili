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
    store = await EducationStore.open();
  });

  AssessmentQuestion question({required String id, required String subject}) {
    return AssessmentQuestion.fromMap({
      'id': id,
      'grade': 'هفتم',
      'subject': subject,
      'chapter': 'مواد',
      'topic': 'ویژگی‌ها',
      'difficulty': 'آسان',
      'prompt': 'حاصل ۲ + ۲ چیست؟',
      'options': ['۳', '۴', '۵', '۶'],
      'correctIndex': 1,
      'explanation': 'چهار پاسخ درست است.',
      'source': 'تألیف شخصی',
      'tags': <String>[],
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> startQuiz(WidgetTester tester, String subject) async {
    await tester.pumpWidget(MaterialApp(home: OfflineQuizPage(store: store)));
    await tester.tap(find.byKey(const Key('quiz_subject_filter')));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    await tester.tap(find.text(subject).last);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    await tester.tap(find.byKey(const Key('start_quiz_button')));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  }

  testWidgets('completes an offline quiz and preserves its question snapshot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const questionId = 'q-offline-complete';
    await store.saveAssessmentQuestion(
      question(id: questionId, subject: 'ریاضی'),
    );
    await store.flushPendingWritesForTesting();

    await startQuiz(tester, 'ریاضی');
    expect(find.text('حاصل ۲ + ۲ چیست؟'), findsOneWidget);

    await tester.tap(find.byKey(const Key('answer_q-offline-complete_1')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('بازبینی و ثبت نهایی'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_submit_quiz')));
    await tester.pumpAndSettle();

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
  });

  testWidgets('does not save or score an empty attempt', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await store.saveAssessmentQuestion(
      question(id: 'q-empty-submit', subject: 'علوم'),
    );
    await store.flushPendingWritesForTesting();

    await startQuiz(tester, 'علوم');

    final submitButton = tester.widget<OutlinedButton>(
      find.byKey(const Key('submit_quiz_button')),
    );
    expect(submitButton.onPressed, isNull);
    expect(
      find.text('برای ثبت آزمون، ابتدا به حداقل یک سؤال پاسخ بده.'),
      findsOneWidget,
    );
    expect(store.assessmentAttempts, isEmpty);
    expect(find.byKey(const Key('confirm_submit_quiz')), findsNothing);
  });
}
