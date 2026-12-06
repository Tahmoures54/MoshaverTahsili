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

  testWidgets('creates an authored question and completes an offline quiz', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: OfflineQuizPage(store: store)));
    expect(find.text('بانک سؤال هنوز خالی است'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_question_button')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byKey(const Key('question_grade')), 'هفتم');
    await tester.enterText(find.byKey(const Key('question_subject')), 'ریاضی');
    await tester.enterText(
      find.byKey(const Key('question_prompt')),
      'حاصل ۲ + ۲ چیست؟',
    );
    await tester.enterText(find.byKey(const Key('question_option_0')), '۳');
    await tester.enterText(find.byKey(const Key('question_option_1')), '۴');
    await tester.enterText(find.byKey(const Key('question_option_2')), '۵');
    await tester.enterText(find.byKey(const Key('question_option_3')), '۶');
    await tester.enterText(
      find.byKey(const Key('question_source')),
      'تألیف شخصی',
    );
    await tester.tap(find.byKey(const Key('save_question_button')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsNothing);
    // The dialog result starts an async encrypted write in its parent. Give
    // that write a frame before asserting against the store's persisted state.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));

    expect(store.assessmentQuestions, hasLength(1));
    expect(find.text('حاصل ۲ + ۲ چیست؟'), findsOneWidget);

    await tester.tap(find.byKey(const Key('start_quiz_button')));
    await tester.pump(const Duration(milliseconds: 300));
    final questionId = store.assessmentQuestions.single.id;
    await tester.tap(find.byKey(Key('answer_' + questionId + '_1')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('بازبینی و ثبت نهایی'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('confirm_submit_quiz')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('نتیجه آزمون'), findsOneWidget);
    expect(find.text('۱ پاسخ درست از ۱ پاسخ داده‌شده'), findsOneWidget);
    expect(store.assessmentAttempts, hasLength(1));
    expect(store.assessmentAttempts.single['percentage'], 100);
    expect(store.assessmentAttempts.single['correctCount'], 1);

    final savedAttempt = store.assessmentAttempts.single;
    final snapshots = savedAttempt['questionSnapshots'] as List;
    expect(snapshots.single['prompt'], 'حاصل ۲ + ۲ چیست؟');
    expect(snapshots.single['options'], ['۳', '۴', '۵', '۶']);

    // Historical evidence must remain readable after the bank item is removed.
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
      // A minimal locally authored question with a traceable source.
      AssessmentQuestion.fromMap({
        'id': 'q-empty-submit',
        'grade': 'هفتم',
        'subject': 'علوم',
        'chapter': 'مواد',
        'topic': 'ویژگی‌ها',
        'difficulty': 'آسان',
        'prompt': 'کدام گزینه درست است؟',
        'options': ['الف', 'ب', 'ج', 'د'],
        'correctIndex': 0,
        'explanation': '',
        'source': 'تألیف شخصی',
        'tags': <String>[],
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );

    await tester.pumpWidget(MaterialApp(home: OfflineQuizPage(store: store)));
    // Grade filtering is not needed here: with no grade selected, the
    // subject list already contains the one authored question's subject.
    await tester.tap(find.byKey(const Key('quiz_subject_filter')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('علوم').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('start_quiz_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('بازبینی و ثبت نهایی'));
    // Empty submission intentionally displays a SnackBar. Do not wait for
    // its full auto-dismiss animation in a widget test.
    await tester.pump();

    expect(store.assessmentAttempts, isEmpty);
    expect(find.byKey(const Key('confirm_submit_quiz')), findsNothing);

    // Advance the fake clock so the intentionally shown SnackBar is closed
    // before widget-test teardown.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
  });
}
