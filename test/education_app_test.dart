import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moshaver_tahsili/education/ai_advisor_service.dart';
import 'package:moshaver_tahsili/education/assessment_pages.dart';
import 'package:moshaver_tahsili/education/analytics_page.dart';
import 'package:moshaver_tahsili/education/learning_coach_page.dart';
import 'package:moshaver_tahsili/education/learning_engine.dart';
import 'package:moshaver_tahsili/education/help_center_page.dart';
import 'package:moshaver_tahsili/education/referral_page.dart'
    show simorghBazaarUrl;
import 'package:moshaver_tahsili/education/study_pages.dart';
import 'package:moshaver_tahsili/education/bazaar_billing_service.dart';
import 'package:moshaver_tahsili/education/credit_shop_page.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'support/memory_secure_local_cipher.dart';
import 'package:moshaver_tahsili/education/ui.dart';
import 'package:moshaver_tahsili/education_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bazaar_billing_service_test.dart' show FakeGateway;

Widget frame(Widget child) => MaterialApp(
  locale: const Locale('fa'),
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('fa')],
  theme: buildAppTheme(),
  builder: (context, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  home: Scaffold(body: child),
);

Future<void> pumpUi(WidgetTester tester) async {
  // SimorghMark intentionally animates continuously; settle only the finite
  // route/scroll transition instead of waiting for every ticker to stop.
  await tester.pump(const Duration(milliseconds: 350));
  // Flush route-removal and post-frame callbacks after finite transitions.
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EducationStore.secureCipherOverride = MemorySecureLocalCipher();
  });

  test('flashcard subject filtering keeps legacy cards grouped separately', () {
    final cards = <Map<String, dynamic>>[
      {'id': 'math', 'subject': 'ریاضی'},
      {'id': 'biology', 'subject': 'زیست‌شناسی'},
      {'id': 'legacy'},
      {'id': 'arabic-letters', 'subject': 'زيست‌شناسي'},
    ];
    expect(
      filterFlashcardsBySubject(cards, 'ریاضی').map((card) => card['id']),
      ['math'],
    );
    expect(
      filterFlashcardsBySubject(
        cards,
        unassignedFlashcardSubject,
      ).map((card) => card['id']),
      ['legacy'],
    );
    expect(
      filterFlashcardsBySubject(cards, allFlashcardSubjects),
      hasLength(4),
    );
    expect(cards.first['subject'], 'ریاضی');
    expect(cards[2].containsKey('subject'), isFalse);
  });

  testWidgets('flashcard screen filters cards by subject', (tester) async {
    final store = await EducationStore.open();
    await store.addCard({
      'id': 'math-filter-card',
      'q': 'حاصل ۲ در ۳؟',
      'a': '۶',
      'subject': 'ریاضی',
      'topic': 'ضرب',
      'interval': 0,
      'ease': 2.5,
      'reps': 0,
      'lapses': 0,
    });
    await store.addCard({
      'id': 'bio-filter-card',
      'q': 'وظیفه میتوکندری؟',
      'a': 'تولید انرژی',
      'subject': 'زیست‌شناسی',
      'topic': 'سلول',
      'interval': 0,
      'ease': 2.5,
      'reps': 0,
      'lapses': 0,
    });
    await tester.pumpWidget(frame(CardsPage(store: store, changed: () {})));
    await pumpUi(tester);
    expect(find.text('حاصل ۲ در ۳؟'), findsOneWidget);
    expect(find.text('وظیفه میتوکندری؟'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('flashcard-subject-ریاضی')));
    await pumpUi(tester);
    expect(find.text('حاصل ۲ در ۳؟'), findsOneWidget);
    expect(find.text('وظیفه میتوکندری؟'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Persian welcome requires privacy acknowledgement before profile',
    (tester) async {
      await tester.pumpWidget(const EducationApp());
      await pumpUi(tester);
      expect(
        find.text('سیمرغ؛ همراه هوشمند مسیر موفقیت تحصیلی'),
        findsOneWidget,
      );
      expect(
        find.textContaining('به دانش‌آموز کمک می‌کند بهتر یاد بگیرد'),
        findsOneWidget,
      );
      expect(find.text('سیمرغ چطور همراهت می‌شود؟'), findsOneWidget);
      expect(find.text('مشاور هوشمند'), findsOneWidget);
      expect(find.text('فلش‌کارت و مرور'), findsOneWidget);
      expect(find.text('سخنی با اولیا و دانش‌آموزان گرامی'), findsOneWidget);
      expect(find.text('جزئیات داده‌ها و راهنمای استفاده'), findsOneWidget);
      final privacyDetails = find.text('جزئیات داده‌ها و راهنمای استفاده');
      await tester.ensureVisible(privacyDetails);
      await pumpUi(tester);
      await tester.tap(privacyDetails);
      await pumpUi(tester);
      expect(find.text('جزئیات داده‌ها و راهنمای استفاده'), findsOneWidget);
      final startButton = find.byKey(const Key('start_button'));
      await tester.dragUntilVisible(
        startButton,
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(startButton).onPressed, isNull);
      await tester.tap(startButton);
      await pumpUi(tester);
      expect(find.text('پایه تحصیلی'), findsNothing);

      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.dragUntilVisible(
        consentCheckbox,
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pump();
      await tester.tap(consentCheckbox);
      await pumpUi(tester);

      await tester.dragUntilVisible(
        startButton,
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(startButton).onPressed, isNotNull);
      await tester.tap(startButton);
      await pumpUi(tester);
      expect(find.text('مقطع تحصیلی'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'سارا احمدی');
      FocusManager.instance.primaryFocus?.unfocus();
      await pumpUi(tester);
      await tester.ensureVisible(find.text('ذخیره پروفایل'));
      await pumpUi(tester);
      await tester.tap(find.text('ذخیره پروفایل'));
      // The dashboard contains an intentionally repeating companion animation;
      // pump a bounded frame instead of waiting for all tickers to settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('درود، سارا!'), findsOneWidget);
      final store = await EducationStore.open();
      expect(store.profile?['fullName'], 'سارا احمدی');
      expect(store.profile?['nickname'], 'سارا');
      expect(store.profile?['grade'], 'متوسطه اول');
      expect(store.profile?['year'], 'هفتم');
    },
  );

  testWidgets('help center explains features and opens the planner', (
    tester,
  ) async {
    var selectedTab = -1;
    await tester.pumpWidget(
      frame(HelpCenterPage(onOpenFeature: (tab) => selectedTab = tab)),
    );

    expect(find.text('راهنمای استفاده از سیمرغ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('رفتن به برنامه'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    final plannerAction = find.ancestor(
      of: find.text('رفتن به برنامه'),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    final plannerButton = tester.widget<ButtonStyleButton>(plannerAction);
    expect(plannerButton.onPressed, isNotNull);
    plannerButton.onPressed!.call();
    await tester.pump();
    expect(selectedTab, 1);
    await tester.scrollUntilVisible(
      find.text('نشان پر سیمرغ چیست؟'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('نشان پر سیمرغ چیست؟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard help button is always available and navigates', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.saveProfile({
      'fullName': 'سارا احمدی',
      'nickname': 'سارا',
      'grade': 'متوسطه اول',
      'year': 'هفتم',
      'field': 'عمومی',
    });
    await tester.pumpWidget(EducationApp(store: store));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byKey(const Key('open_help_center')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('راهنمای استفاده از سیمرغ'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('رفتن به برنامه'),
      240,
      scrollable: find
          .descendant(
            of: find.byType(HelpCenterPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final plannerAction = find.ancestor(
      of: find.text('رفتن به برنامه'),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    final plannerButton = tester.widget<ButtonStyleButton>(plannerAction);
    expect(plannerButton.onPressed, isNotNull);
    plannerButton.onPressed!.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.text('راهنمای استفاده از سیمرغ'), findsNothing);
    expect(find.text('برنامه مطالعه من'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard shows local learning summary and quick actions', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.saveProfile({
      'fullName': 'سارا احمدی',
      'nickname': 'سارا',
      'grade': 'متوسطه اول',
      'year': 'هفتم',
      'field': 'عمومی',
    });
    await tester.pumpWidget(EducationApp(store: store));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('درود، سارا!'), findsOneWidget);
    expect(find.text('قدم بعدی امروز'), findsOneWidget);

    await tester.ensureVisible(find.text('روند یادگیری'));
    await pumpUi(tester);
    expect(find.text('روند یادگیری'), findsOneWidget);

    await tester.ensureVisible(find.text('دسترسی سریع'));
    await pumpUi(tester);
    expect(find.text('دسترسی سریع'), findsOneWidget);
    await tester.ensureVisible(find.text('مربی یادگیری من'));
    await pumpUi(tester);
    expect(find.text('مربی یادگیری من'), findsOneWidget);
    final coachAction = find.byKey(const Key('open_learning_coach'));
    expect(coachAction, findsOneWidget);
    await tester.ensureVisible(coachAction);
    await tester.pump();
    await tester.tap(coachAction);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('قدم بعدی را آگاهانه انتخاب کنیم'), findsOneWidget);
    Navigator.of(tester.element(find.byType(LearningCoachPage))).pop();
    await pumpUi(tester);

    await tester.ensureVisible(find.text('برنامه مطالعه'));
    await pumpUi(tester);
    expect(find.text('برنامه مطالعه'), findsOneWidget);
    await tester.ensureVisible(find.text('امکانات بیشتر'));
    await pumpUi(tester);
    await tester.tap(find.text('امکانات بیشتر'));
    await pumpUi(tester);
    await tester.ensureVisible(find.text('روش‌های مؤثر مطالعه'));
    await pumpUi(tester);
    expect(find.text('روش‌های مؤثر مطالعه'), findsOneWidget);
    await tester.ensureVisible(find.text('معرفی سیمرغ به دوستان'));
    await pumpUi(tester);
    expect(find.text('معرفی سیمرغ به دوستان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rejects malformed task durations before dashboard rendering', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await expectLater(
      store.addTask({
        'id': 'bad-duration',
        'title': 'کار واردشده',
        'minutes': 'نامعتبر',
        'done': true,
        'completedAt': DateTime.now().toIso8601String(),
      }),
      throwsA(isA<LocalDataException>()),
    );
    expect(store.tasks, isEmpty);
  });

  testWidgets('editing profile preserves unrelated existing settings', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.saveProfile({
      'fullName': 'آزمون دانش‌آموز',
      'nickname': 'آزمون',
      'grade': 'متوسطه اول',
      'year': 'هفتم',
      'field': 'عمومی',
      'goal': 'پیشرفت',
      'dailyMinutes': 90,
      'aiContextConsent': true,
      'customPreference': 'keep-me',
    });
    await tester.pumpWidget(
      frame(
        Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showProfileSheet(context, store),
              child: const Text('ویرایش'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ویرایش'));
    await pumpUi(tester);
    await tester.scrollUntilVisible(
      find.text('ذخیره پروفایل'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpUi(tester);
    await tester.tap(find.text('ذخیره پروفایل'));
    await pumpUi(tester);
    expect(store.profile?['dailyMinutes'], 90);
    expect(store.profile?['aiContextConsent'], isTrue);
    expect(store.profile?['customPreference'], 'keep-me');
  });

  testWidgets('AI profile context consent is opt-in and can be revoked', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.saveProfile({
      'fullName': 'سارا احمدی',
      'nickname': 'سارا',
      'grade': 'متوسطه اول',
      'year': 'هفتم',
      'field': 'عمومی',
    });
    await tester.pumpWidget(
      frame(
        Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showProfileSheet(context, store),
              child: const Text('ویرایش پروفایل'),
            ),
          ),
        ),
      ),
    );

    final editProfileButton = find.text('ویرایش پروفایل');
    await tester.ensureVisible(editProfileButton);
    await pumpUi(tester);
    await tester.tap(editProfileButton);
    await pumpUi(tester);
    final consentLabel = find.text('اجازه استفاده سیمرغ از زمینه تحصیلی');
    await tester.ensureVisible(consentLabel);
    await pumpUi(tester);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.ancestor(
              of: consentLabel,
              matching: find.byType(CheckboxListTile),
            ),
          )
          .value,
      isFalse,
    );
    await tester.tap(consentLabel);
    await pumpUi(tester);
    await tester.ensureVisible(find.text('ذخیره پروفایل'));
    await pumpUi(tester);
    await tester.tap(find.text('ذخیره پروفایل'));
    await pumpUi(tester);
    expect(store.profile?['aiProfileContextConsent'], isTrue);

    await tester.tap(find.text('ویرایش پروفایل'));
    await pumpUi(tester);
    await tester.ensureVisible(consentLabel);
    await pumpUi(tester);
    await tester.tap(consentLabel);
    await pumpUi(tester);
    await tester.ensureVisible(find.text('ذخیره پروفایل'));
    await pumpUi(tester);
    await tester.tap(find.text('ذخیره پروفایل'));
    await pumpUi(tester);
    expect(store.profile?['aiProfileContextConsent'], isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard weekly progress uses completion date rather than creation date',
    (tester) async {
      final store = await EducationStore.open();
      final now = DateTime.now();
      await store.saveProfile({
        'fullName': 'آزمون',
        'nickname': 'آزمون',
        'grade': 'متوسطه دوم',
        'year': 'دهم',
        'field': 'عمومی',
      });
      await store.addTask({
        'id': 'completed-recently',
        'title': 'مرور فصل اول',
        'subject': 'ریاضی',
        'minutes': 35,
        'done': true,
        'createdAt': now.subtract(const Duration(days: 20)).toIso8601String(),
        'completedAt': now.subtract(const Duration(days: 2)).toIso8601String(),
      });
      await store.addTask({
        'id': 'completed-long-ago',
        'title': 'تمرین قدیمی',
        'subject': 'فیزیک',
        'minutes': 50,
        'done': true,
        'createdAt': now.subtract(const Duration(days: 20)).toIso8601String(),
        'completedAt': now.subtract(const Duration(days: 12)).toIso8601String(),
      });
      await tester.pumpWidget(MaterialApp(home: Dashboard(store: store)));
      await tester.pump();
      await tester.drag(
        find.byKey(const PageStorageKey<String>('education-home-scroll')),
        const Offset(0, -420),
      );
      await pumpUi(tester);
      expect(find.text('کار تکمیل‌شده در ۷ روز'), findsOneWidget);
      expect(find.text('دقیقه ثبت‌شده در ۷ روز'), findsOneWidget);
      expect(find.text('۳۵'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('planner edits a saved task and preserves completion metadata', (
    tester,
  ) async {
    final store = await EducationStore.open();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    const completedAt = '2026-12-25T10:00:00.000';
    await store.addTask({
      'id': 'editable-task',
      'title': 'مرور فصل اول',
      'subject': 'ریاضی',
      'minutes': 30,
      'done': true,
      'completedAt': completedAt,
      'dueDate': today,
    });

    await tester.pumpWidget(frame(PlannerPage(store: store, changed: () {})));
    await pumpUi(tester);
    final actions = find.byKey(const ValueKey('task_actions_editable-task'));
    await tester.scrollUntilVisible(
      actions,
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('planner_list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ویرایش'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('task_title_field')),
      'حل تمرین جدید',
    );
    await tester.enterText(find.byKey(const Key('task_duration_field')), '۴۵');
    await tester.tap(find.text('ذخیره تغییرات'));
    await pumpUi(tester);

    expect(store.tasks.single['title'], 'حل تمرین جدید');
    expect(store.tasks.single['minutes'], 45);
    expect(store.tasks.single['subject'], 'ریاضی');
    expect(store.tasks.single['done'], isTrue);
    expect(store.tasks.single['completedAt'], completedAt);
    expect(store.tasks.single['dueDate'], today);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adaptive planner previews changes and requires confirmation', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.addTask({
      'id': 'overdue',
      'title': 'تمرین جبر',
      'subject': 'ریاضی',
      'minutes': 30,
      'done': false,
      'dueDate': '2020-01-01',
    });
    await tester.pumpWidget(frame(PlannerPage(store: store, changed: () {})));
    final smartPlanButton = find.text('ساخت برنامه هوشمند');
    await tester.scrollUntilVisible(
      smartPlanButton,
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('planner_list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await pumpUi(tester);
    await tester.tap(smartPlanButton);
    await pumpUi(tester);
    expect(store.tasks.single['dueDate'], '2020-01-01');
    expect(find.text('اعمال برنامه'), findsOneWidget);
    await tester.tap(find.text('فعلاً نه'));
    await pumpUi(tester);
    expect(store.tasks.single['dueDate'], '2020-01-01');

    await tester.scrollUntilVisible(
      smartPlanButton,
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('planner_list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await pumpUi(tester);
    await tester.tap(smartPlanButton);
    await pumpUi(tester);
    await tester.tap(find.text('اعمال برنامه'));
    await pumpUi(tester);
    expect(store.tasks.single['dueDate'], isNot('2020-01-01'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard fits compact and regular phones and navigates locally',
    (tester) async {
      for (final size in [const Size(320, 568), const Size(390, 844)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final store = await EducationStore.open();
        await store.saveProfile({
          'grade': 'متوسطه دوم',
          'year': 'دهم',
          'field': 'ریاضی',
        });
        await tester.pumpWidget(EducationApp(store: store));
        await pumpUi(tester);
        expect(find.text('درود بر جوینده دانایی!'), findsOneWidget);
        await tester.ensureVisible(find.text('قدم بعدی امروز'));
        await pumpUi(tester);
        await pumpUi(tester);
        expect(find.text('قدم بعدی امروز'), findsOneWidget);
        await tester.ensureVisible(find.text('روند یادگیری'));
        await pumpUi(tester);
        await pumpUi(tester);
        expect(find.text('روند یادگیری'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.calendar_month_outlined).last);
        await pumpUi(tester);
        expect(find.text('افزودن برنامه'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.assessment_outlined).last);
        await pumpUi(tester);
        expect(find.text('ثبت نمره'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );

  test('examPercentage rejects a zero maximum instead of dividing by zero', () {
    expect(examPercentage({'score': 0, 'max': 0}), isNull);
    expect(examPercentage({'score': 1, 'max': 0}), isNull);
    expect(examPercentage({'score': 1, 'max': -1}), isNull);
  });

  testWidgets('study task and exam forms validate and persist input', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await tester.pumpWidget(frame(PlannerPage(store: store, changed: () {})));
    await tester.tap(find.text('افزودن برنامه'));
    await pumpUi(tester);
    await tester.tap(find.text('افزودن'));
    await pumpUi(tester);
    expect(find.text('عنوان کار را بنویس.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'حل تمرین ریاضی');
    await tester.enterText(find.byType(TextFormField).at(2), '۴۵');
    await tester.tap(find.text('افزودن'));
    await pumpUi(tester);
    expect(store.tasks.single['minutes'], 45);
    expect(store.tasks.single['title'], 'حل تمرین ریاضی');

    await tester.pumpWidget(frame(ExamsPage(store: store, changed: () {})));
    await tester.tap(find.text('ثبت نمره'));
    await pumpUi(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'ریاضی');
    await tester.enterText(find.byType(TextFormField).at(1), '۱۸');
    await tester.tap(find.widgetWithText(FilledButton, 'ثبت نمره'));
    await pumpUi(tester);
    expect(store.exams.single['score'], 18);
    expect(examPercentage(store.exams.single), 90);
  });

  testWidgets(
    'students can share one selected flashcard without sharing review history',
    (tester) async {
      final store = await EducationStore.open();
      await store.addCard({
        'id': 'share-card-1',
        'q': 'فتوسنتز چیست؟',
        'a': 'فرایندی است که گیاه با نور، آب و دی‌اکسیدکربن غذا می‌سازد.',
        'topic': 'زیست‌شناسی',
        'interval': 0,
        'ease': 2.5,
        'reps': 0,
        'lapses': 0,
        'dueAt': DateTime.now().toIso8601String(),
      });
      const channel = MethodChannel('ir.moshaver.tahsili/share');
      String? sharedText;
      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'shareText');
        sharedText = (call.arguments as Map)['text'] as String;
        return true;
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );

      await tester.pumpWidget(frame(CardsPage(store: store, changed: () {})));
      await pumpUi(tester);
      await tester.tap(find.text('نمایش پاسخ'));
      await pumpUi(tester);
      final shareButton = find.byKey(
        const ValueKey('flashcard-share-share-card-1'),
      );
      await tester.ensureVisible(shareButton);
      await tester.tap(shareButton);
      await pumpUi(tester);

      expect(sharedText, contains('فتوسنتز چیست؟'));
      expect(sharedText, contains('فرایندی است که گیاه'));
      expect(sharedText, contains('زیست‌شناسی'));
      expect(sharedText, contains(simorghStudyDownloadUrl));
      expect(sharedText!.length, lessThanOrEqualTo(4000));

      final copyButton = find.byKey(
        const ValueKey('flashcard-copy-share-card-1'),
      );
      await tester.ensureVisible(copyButton);
      await tester.tap(copyButton);
      await pumpUi(tester);
      expect(clipboardText, sharedText);
      expect(tester.takeException(), isNull);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    },
  );
  testWidgets(
    'students can share or copy one AI answer without sharing their question',
    (tester) async {
      final store = await EducationStore.open();
      await store.saveMessages([
        {
          'id': 'student-question-1',
          'role': 'user',
          'content': 'این پرسش شخصی نباید در پیام اشتراکی باشد.',
          'status': 'completed',
          'createdAt': '2026-12-16T08:00:00Z',
        },
        {
          'id': 'answer-1',
          'role': 'assistant',
          'content':
              'برای یادگیری بهتر، پس از مطالعه کتاب را ببند و نکته‌ها را از حافظه توضیح بده.',
          'status': 'completed',
          'createdAt': '2026-12-16T08:00:01Z',
        },
      ]);

      const channel = MethodChannel('ir.moshaver.tahsili/share');
      final sharedTexts = <String>[];
      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'shareText');
        sharedTexts.add((call.arguments as Map)['text'] as String);
        return true;
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );

      await tester.pumpWidget(frame(AdvisorPage(store: store)));
      await pumpUi(tester);
      final shareButton = find.byKey(const ValueKey('advisor-share-answer-1'));
      await tester.ensureVisible(shareButton);
      await tester.tap(shareButton);
      await pumpUi(tester);

      expect(sharedTexts, hasLength(1));
      expect(sharedTexts.single, contains('پاسخ آموزشی سیمرغ'));
      expect(sharedTexts.single, contains('برای یادگیری بهتر'));
      expect(sharedTexts.single, contains(simorghBazaarUrl));
      expect(sharedTexts.single, isNot(contains('این پرسش شخصی')));
      expect(sharedTexts.single.length, lessThanOrEqualTo(4000));

      final copyButton = find.byKey(const ValueKey('advisor-copy-answer-1'));
      await tester.ensureVisible(copyButton);
      await tester.tap(copyButton);
      await pumpUi(tester);
      expect(clipboardText, sharedTexts.single);
      expect(tester.takeException(), isNull);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    },
  );
  testWidgets(
    'advisor keeps failed question retryable and never displays it as an AI answer',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        EducationStore.walletKey: jsonEncode({
          'version': 2,
          'credits': 1,
          'successful_uses': 2,
          'purchase_tokens': <String, dynamic>{},
          'requests': <String, dynamic>{},
          'transactions': <Map<String, dynamic>>[],
        }),
      });
      final store = await EducationStore.open();
      expect(store.successfulAiUses, 2);
      expect(store.freeAiUsesRemaining, 0);
      var calls = 0;
      await store.saveMessages([
        {
          'id': 'previous-failed',
          'role': 'user',
          'content': 'پرسش ناموفق قبلی',
          'status': 'failed',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ]);
      final service = AiAdvisorService(
        store: store,
        apiKey: 'test-key',
        timeout: const Duration(seconds: 2),
        client: MockClient((_) async {
          calls++;
          return calls == 1
              ? http.Response('unavailable', 503)
              : http.Response(
                  jsonEncode({
                    'choices': [
                      {
                        'message': {'content': 'Recovered after retry'},
                      },
                    ],
                  }),
                  200,
                );
        }),
      );
      await tester.pumpWidget(
        frame(AdvisorPage(store: store, service: service)),
      );
      await pumpUi(tester);
      final composer = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'با سیمرغ حرف بزن…',
      );
      expect(composer, findsOneWidget);
      await tester.enterText(composer, 'چطور بهتر مطالعه کنم؟');
      await tester.pump();
      final sendButton = find.ancestor(
        of: find.byTooltip('ارسال پیام به سیمرغ'),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(sendButton).onPressed, isNotNull);
      tester.widget<IconButton>(sendButton).onPressed!.call();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 350)),
      );
      await pumpUi(tester);
      expect(store.messages.last['role'], 'user');
      expect(store.messages.last['content'], 'چطور بهتر مطالعه کنم؟');
      expect(store.credits, 1);
      expect(store.messages.last['status'], 'failed');
      final requestId = store.messages
          .lastWhere((message) => message['role'] == 'user')['id']
          .toString();
      final failedWallet = store.walletSnapshot;
      expect(failedWallet['requests'][requestId]['charge'], 'credit');
      expect(failedWallet['requests'][requestId]['status'], 'refunded');
      final retryButton = find.byKey(ValueKey('advisor-retry-$requestId'));
      expect(find.text('تلاش دوباره همین درخواست'), findsWidgets);
      await tester.ensureVisible(retryButton);
      await pumpUi(tester);
      await pumpUi(tester);
      expect(retryButton, findsOneWidget);
      expect(tester.widget<TextButton>(retryButton).onPressed, isNotNull);
      tester.widget<TextButton>(retryButton).onPressed!.call();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 3)),
      );
      await tester.pump();
      await pumpUi(tester);
      expect(calls, 2);
      final completedWallet = store.walletSnapshot;
      expect(completedWallet['requests'][requestId]['charge'], 'credit');
      expect(completedWallet['requests'][requestId]['status'], 'completed');
      expect(completedWallet['credits'], 0);
      expect(store.credits, 0);
      expect(
        store.messages.last['status'],
        'completed',
        reason: 'AI turn failed: ${store.messages.last['content']}',
      );
      expect(
        store.messages.where((message) => message['role'] == 'user'),
        hasLength(2),
      );
      expect(store.messages.first['id'], 'previous-failed');
      expect(store.messages.first['status'], 'failed');
      expect(store.messages.last['content'], contains('Recovered after retry'));
      await tester.pumpWidget(const SizedBox());
      service.dispose();
    },
  );

  testWidgets(
    'Simorgh teaching evaluates a student answer and persists lesson progress',
    (tester) async {
      final store = await EducationStore.open();
      await store.saveProfile({
        'grade': 'پایه محرمانه',
        'year': 'یازدهم',
        'aiProfileContextConsent': false,
      });
      var teachingProviderCalls = 0;
      String? teachingPrompt;
      final service = AiAdvisorService(
        store: store,
        apiKey: 'test-key',
        client: MockClient((request) async {
          teachingProviderCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final messages = body['messages'] as List;
          teachingPrompt = messages.first['content']?.toString();
          final evaluation = teachingProviderCalls == 1
              ? {
                  'feedback': 'برای شروع، این پرسش را بررسی کن.',
                  'outcome': 'unclear',
                  'error': 'unknown',
                  'nextQuestion': 'یک دوم یعنی چه؟',
                }
              : {
                  'feedback': 'آفرین؛ پاسخ تو درست بود.',
                  'outcome': 'correct',
                  'error': 'unknown',
                  'nextQuestion': 'یک مثال دیگر حل کن.',
                };
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': jsonEncode(evaluation)},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await tester.pumpWidget(
        frame(AdvisorPage(store: store, service: service)),
      );
      expect(store.hasActiveAiRequests, isFalse);
      await pumpUi(tester);
      final startTeachingButton = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('simorgh-start-teaching')),
      );
      expect(startTeachingButton.onPressed, isNotNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey('simorgh-start-teaching')),
      );
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('simorgh-start-teaching')));
      await tester.pump();
      await pumpUi(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'کسرها');
      await tester.tap(find.widgetWithText(FilledButton, 'شروع ارزیابی'));
      await pumpUi(tester);
      expect(store.teachingSessions.single['stage'], 'diagnostic');
      expect(find.textContaining('روش تدریس سیمرغ'), findsOneWidget);
      final sendButton = find.ancestor(
        of: find.byTooltip('ارسال پیام به سیمرغ'),
        matching: find.byType(IconButton),
      );

      // First send the prepared prompt to receive the diagnostic question.
      tester.widget<IconButton>(sendButton).onPressed!.call();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await pumpUi(tester);
      expect(teachingProviderCalls, 1);
      expect(store.teachingSessions.single['diagnosticCount'], 0);
      expect(store.messages.last['content'], contains('یک دوم یعنی چه؟'));

      // Only the student's subsequent answer is eligible for evaluation.
      final composer = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'با سیمرغ حرف بزن…',
      );
      expect(composer, findsOneWidget);
      await tester.enterText(composer, 'یک دوم یعنی نصف');
      await pumpUi(tester);
      final answerSendButton = find.ancestor(
        of: find.byTooltip('ارسال پیام به سیمرغ'),
        matching: find.byType(IconButton),
      );
      expect(
        tester.widget<IconButton>(answerSendButton).onPressed,
        isNotNull,
        reason:
            'The composer must enable send after entering the student answer.',
      );
      tester.widget<IconButton>(answerSendButton).onPressed!.call();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await pumpUi(tester);
      expect(teachingProviderCalls, 2);
      expect(teachingPrompt, contains('ساختار دقیق'));
      expect(teachingPrompt, contains('پرسش شماره 1 از 3'));
      expect(teachingPrompt, contains('پایه تحصیلی مشخص نشده'));
      expect(teachingPrompt, isNot(contains('پایه محرمانه')));
      expect(teachingPrompt, isNot(contains('یازدهم')));
      expect(store.messages.last['status'], 'completed');
      expect(
        store.messages.last['content'],
        contains('آفرین؛ پاسخ تو درست بود.'),
      );
      expect(
        store.teachingSessions.single['diagnosticCount'],
        1,
        reason:
            'Teaching answer did not advance the active session. '
            'Session: ${store.teachingSessions.single}; '
            'last message: ${store.messages.last}.',
      );
      expect(store.teachingSessions.single['diagnosticCorrect'], 1);
      final evaluatedFeedback = find.textContaining('آفرین؛ پاسخ تو درست بود.');
      // The advisor transcript is a lazy ListView; scroll the completed
      // assistant message into the viewport before asserting its rendering.
      await tester.scrollUntilVisible(
        evaluatedFeedback,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await pumpUi(tester);
      expect(evaluatedFeedback, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      service.dispose();
    },
  );

  test('local record IDs remain unique when the clock has not advanced', () {
    final first = newId('record');
    final second = newId('record');
    expect(first, isNot(second));
  });

  testWidgets(
    'Simorgh chat carries model evaluations across diagnostic, practice and reteaching stages',
    (tester) async {
      final store = await EducationStore.open();
      // This scenario exercises ten successful turns; fund the local wallet
      // explicitly so the test measures teaching transitions, not exhaustion.
      await store.grantProduct(
        productId: 'credit_10',
        purchaseToken: 'teaching-lifecycle-test',
        creditsToAdd: 100,
      );
      final outcomes = [
        'correct',
        'correct',
        'correct',
        'partial',
        'malformed',
        'correct',
        'correct',
        'correct',
        'correct',
        'incorrect',
      ];
      final prompts = <String>[];
      var call = 0;
      final service = AiAdvisorService(
        store: store,
        apiKey: 'test-key',
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final messages = body['messages'] as List;
          prompts.add(messages.first['content'].toString());
          final outcome = outcomes[call++];
          final content = outcome == 'malformed'
              ? 'پاسخ غیرساختاریافته مدل'
              : jsonEncode({
                  'feedback': 'بازخورد مرحله $call',
                  'outcome': outcome,
                  'error': outcome == 'partial' ? 'procedural' : 'unknown',
                  'nextQuestion': 'پرسش بعدی مرحله $call',
                });
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': content},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      await tester.pumpWidget(
        frame(AdvisorPage(store: store, service: service)),
      );
      expect(store.hasActiveAiRequests, isFalse);
      final startTeachingButton = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('simorgh-start-teaching')),
      );
      expect(startTeachingButton.onPressed, isNotNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey('simorgh-start-teaching')),
      );
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('simorgh-start-teaching')));
      await tester.pump();
      await pumpUi(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'کسرها');
      await tester.tap(find.widgetWithText(FilledButton, 'شروع ارزیابی'));
      await pumpUi(tester);

      Future<void> answer(String value) async {
        final previousCall = call;
        final composer = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.hintText == 'با سیمرغ حرف بزن…',
        );
        expect(composer, findsOneWidget);
        await tester.enterText(composer, value);
        await tester.pump();
        final sendButton = find.byWidgetPredicate(
          (widget) =>
              widget is IconButton && widget.tooltip == 'ارسال پیام به سیمرغ',
        );
        expect(sendButton, findsOneWidget);
        final sendAction = tester.widget<IconButton>(sendButton).onPressed;
        expect(sendAction, isNotNull);
        sendAction!();
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await pumpUi(tester);
        expect(
          call,
          previousCall + 1,
          reason: 'Exactly one provider turn should be used for: $value',
        );
        expect(tester.takeException(), isNull);
      }

      await answer('پاسخ تشخیصی اول');
      expect(store.teachingSessions.single['stage'], 'diagnostic');
      await answer('پاسخ تشخیصی دوم');
      expect(store.teachingSessions.single['stage'], 'diagnostic');
      await answer('پاسخ تشخیصی سوم');
      expect(store.teachingSessions.single['stage'], 'guidedPractice');
      expect(store.messages.last['content'], contains('بازخورد مرحله 3'));
      expect(
        store.messages.last['content'],
        contains('مرحله بعدی آموزش آماده است'),
      );
      await answer('تمرین نیمه‌درست');
      expect(store.teachingSessions.single['stage'], 'reteach');
      expect(store.teachingSessions.single['lastError'], 'procedural');
      await answer('پاسخ بازآموزی');

      // A malformed provider payload is visible as a safe retry message and
      // cannot change the deterministic lesson state or its counters.
      expect(store.teachingSessions.single['stage'], 'reteach');
      expect(store.teachingSessions.single['practiceAttempts'], 1);
      expect(store.teachingSessions.single['reteachCount'], 1);
      expect(
        store.messages.last['content'],
        contains('پاسخ آموزشی قالب معتبری نداشت'),
      );

      // Continue through reteaching, guided practice and all three transfer
      // questions. A completed lesson is archived, not restored as active.
      await answer('پاسخ بازآموزی معتبر');
      expect(store.teachingSessions.single['stage'], 'guidedPractice');
      await answer('تمرین درست');
      expect(store.teachingSessions.single['stage'], 'masteryCheck');
      await answer('سنجش انتقال اول');
      expect(store.teachingSessions.single['masteryCount'], 1);
      await answer('سنجش انتقال دوم');
      expect(store.teachingSessions.single['masteryCount'], 2);
      await answer('سنجش انتقال سوم');
      expect(store.teachingSessions.single['stage'], 'completed');
      expect(store.teachingSessions.single['active'], isFalse);
      final reopenedStore = await EducationStore.open(preferences: store.prefs);
      expect(reopenedStore.teachingSessions.single['active'], isFalse);

      expect(call, 10);
      expect(prompts[0], contains('پرسش شماره 1 از 3'));
      expect(prompts[1], contains('پرسش شماره 2 از 3'));
      expect(prompts[2], contains('پرسش شماره 3 از 3'));
      expect(prompts[3], contains('مرحله فعلی تمرین هدایت‌شده'));
      expect(prompts[4], contains('مرحله فعلی بازآموزی'));
      expect(prompts[0], contains('calculation یعنی خطای عددی'));
      expect(prompts[0], contains('حدس را جای شواهد نگذار'));
      expect(prompts[0], contains('partial برای مسیر درست اما ناقص'));
      final assistantMessages = store.messages
          .where((message) => message['role'] == 'assistant')
          .toList();
      expect(assistantMessages, hasLength(10));
      expect(assistantMessages[3]['content'], contains('بازخورد مرحله 4'));
      expect(store.teachingSessions.single['diagnosticCount'], 3);
      expect(store.teachingSessions.single['diagnosticCorrect'], 3);
      expect(store.teachingSessions.single['practiceAttempts'], 2);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      service.dispose();
    },
  );

  testWidgets('shop shows balance, packages, purchase result and history', (
    tester,
  ) async {
    final store = await EducationStore.open();
    final gateway = FakeGateway();
    final billing = BazaarBillingService(
      store,
      gateway: gateway,
      publicKey: 'test-key',
      catalogConfirmed: true,
      supportedPlatform: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: CreditShopPage(store: store, billing: billing),
      ),
    );
    await pumpUi(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(
      find.text('خرید از بازار'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpUi(tester);
    await tester.tap(find.text('خرید از بازار').first);
    await pumpUi(tester);
    expect(store.credits, 105);
    await tester.scrollUntilVisible(
      find.text('تاریخچه پرها'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpUi(tester);
    expect(find.text('تاریخچه پرها'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'study guide share message includes content and Bazaar download link',
    () {
      final message = StudyTipsPage.buildShareText(0);
      expect(message, contains('یادآوری فعال؛ مهم‌ترین تمرین حافظه'));
      expect(message, contains('تمرین پیشنهادی:'));
      expect(
        message,
        contains('https://cafebazaar.ir/app/ir.moshaver.tahsili'),
      );
      expect(message, contains('سیمرغ را نصب کن'));
    },
  );

  testWidgets(
    'study guide share action opens native chooser with selected content',
    (tester) async {
      const channel = MethodChannel('ir.moshaver.tahsili/share');
      String? sharedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'shareText');
        sharedText = (call.arguments as Map)['text'] as String;
        return true;
      });

      await tester.pumpWidget(const MaterialApp(home: StudyTipsPage()));
      await pumpUi(tester);
      await tester.scrollUntilVisible(
        find.text('یادآوری فعال؛ مهم‌ترین تمرین حافظه'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('study_share_0')));
      await pumpUi(tester);

      expect(sharedText, contains('یادآوری فعال؛ مهم‌ترین تمرین حافظه'));
      expect(
        sharedText,
        contains('https://cafebazaar.ir/app/ir.moshaver.tahsili'),
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    },
  );

  testWidgets('offline study guide supports local practice and feedback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: StudyTipsPage()));
    await pumpUi(tester);
    expect(find.text('روش‌های مؤثر مطالعه'), findsOneWidget);
    expect(find.text('یادآوری فعال؛ مهم‌ترین تمرین حافظه'), findsOneWidget);
    final selectFirstMethod = find.byKey(const Key('study_select_0'));
    await tester.ensureVisible(selectFirstMethod);
    await tester.tap(selectFirstMethod);
    await pumpUi(tester);
    expect(find.text('تمرین کوتاه تو'), findsOneWidget);
    final completeFirstExercise = find.byKey(const Key('study_complete_0'));
    await tester.ensureVisible(completeFirstExercise);
    await tester.tap(completeFirstExercise);
    await pumpUi(tester);
    final helpfulFeedback = find.byKey(const Key('study_feedback_helpful_0'));
    await tester.ensureVisible(helpfulFeedback);
    await tester.tap(helpfulFeedback);
    await pumpUi(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('simorgh.study_guide.completed.v1'), ['0']);
    expect(prefs.getStringList('simorgh.study_guide.feedback.v1'), ['0:1']);
    await tester.pumpWidget(const MaterialApp(home: StudyTipsPage()));
    await pumpUi(tester);
    expect(find.text('این تمرین را انجام داده‌ای.'), findsOneWidget);
    expect(find.text('بازخوردت روی همین دستگاه ذخیره شد.'), findsOneWidget);
    expect(StudyTipsPage.tips.any((tip) => tip.$1 == 'مرور فاصله‌دار'), isTrue);
    expect(
      StudyTipsPage.tips.any(
        (tip) => tip.$1 == 'تحلیل اشتباه‌ها و آمادگی امتحان',
      ),
      isTrue,
    );
    final audioTip = StudyTipsPage.tips.firstWhere(
      (tip) => tip.$1 == 'شنیدن و تصویرسازی ذهنی',
    );
    expect(
      audioTip.$2,
      contains(
        'صوت می‌تواند مکمل کتاب و تصویر باشد؛ برای همه درس‌ها جایگزین آن‌ها نیست.',
      ),
    );
  });
  testWidgets(
    'ConsultationRunner does not dispose an injected shared AI service',
    (tester) async {
      final store = await EducationStore.open();
      final sharedClient = _TrackingHttpClient();
      final sharedService = AiAdvisorService(
        apiKey: 'test-key',
        client: sharedClient,
      );

      await tester.pumpWidget(
        frame(
          ConsultationRunner(
            store: store,
            service: sharedService,
            kind: 'academic',
            title: 'آزمون مالکیت سرویس',
            question: 'یک پرسش آزمایشی',
            autoStart: false,
          ),
        ),
      );
      await tester.pumpWidget(frame(const SizedBox.shrink()));
      expect(sharedClient.closed, isFalse);

      final answer = await tester.runAsync(
        () => sharedService.ask(
          profile: null,
          history: const [],
          question: 'سرویس هنوز فعال است؟',
        ),
      );
      expect(answer, 'پاسخ آزمایشی');
      expect(sharedClient.calls, 1);
      sharedService.dispose();
      expect(sharedClient.closed, isFalse);
      sharedClient.close();
    },
  );

  testWidgets('analytics tolerates malformed legacy teaching counters', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await store.saveTeachingSessions([
      {
        'id': 'legacy-lesson',
        'active': false,
        'topic': 'درس قدیمی',
        'stage': 'unknown',
        'diagnosticCount': 'نامعتبر',
        'masteryCorrect': 1.5,
      },
    ]);
    await tester.pumpWidget(frame(AnalyticsPage(store: store)));
    await pumpUi(tester);
    // Inactive malformed legacy sessions are excluded from active lesson cards.
    expect(tester.takeException(), isNull);
  });

  testWidgets("learning coach shows and completes today's scheduled tasks", (
    tester,
  ) async {
    final store = await EducationStore.open();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    await store.addTask({
      'id': 'today-task',
      'title': 'مرور فصل اول',
      'minutes': 25,
      'done': false,
      'dueDate': today,
    });

    await tester.pumpWidget(frame(LearningCoachPage(store: store)));
    await pumpUi(tester);

    expect(find.text('کارهای برنامه امروز'), findsOneWidget);
    expect(find.text('مرور فصل اول'), findsOneWidget);
    final task = find.byKey(const ValueKey('coach-today-task-today-task'));
    expect(task, findsOneWidget);
    await tester.ensureVisible(task);
    await tester.tap(task);
    await pumpUi(tester);

    expect(store.tasks.single['done'], isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('learning coach shows a grounded progress report', (
    tester,
  ) async {
    final store = await EducationStore.open();
    final now = DateTime.now();
    await store.addExam({
      'id': 'report-exam-1',
      'subject': 'ریاضی',
      'score': 12,
      'max': 20,
      'createdAt': now.subtract(const Duration(days: 8)).toIso8601String(),
    });
    await store.addExam({
      'id': 'report-exam-2',
      'subject': 'ریاضی',
      'score': 16,
      'max': 20,
      'createdAt': now.toIso8601String(),
    });
    await store.addTask({
      'id': 'report-task',
      'title': 'تمرین ثبت‌شده',
      'minutes': 30,
      'done': false,
      'dueDate': now.toIso8601String().substring(0, 10),
    });
    await store.toggleTask('report-task');
    await store.addCard({
      'id': 'report-card',
      'front': 'پرسش',
      'back': 'پاسخ',
      // Cards without a dueAt are immediately due by the learning-engine
      // contract; this avoids depending on wall-clock parsing in a widget test.
    });
    expect(store.cards, hasLength(1));
    expect(isCardDue(store.cards.single, now), isTrue);
    final computedReport = buildLearningReport(
      exams: store.exams,
      tasks: store.tasks,
      cards: store.cards,
      now: now,
    );
    expect(computedReport.dueCards, 1);

    await tester.pumpWidget(frame(LearningCoachPage(store: store)));
    await pumpUi(tester);

    final reportHeading = find.text('گزارش پیشرفت ثبت‌شده');
    for (
      var attempt = 0;
      attempt < 12 && reportHeading.evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await pumpUi(tester);
    }
    expect(reportHeading, findsOneWidget);
    expect(find.text('نتیجه درس‌ها'), findsOneWidget);
    expect(find.text('ریاضی'), findsOneWidget);
    expect(find.text('کارهای تکمیل‌شده در چهار بازه هفت‌روزه'), findsOneWidget);
    final dueCardSummary = find.textContaining(
      'فلش‌کارت برای مرور سررسید شده است',
    );
    // ListView builds children lazily; scroll until this off-screen child
    // is created instead of calling ensureVisible on a nonexistent element.
    await tester.scrollUntilVisible(dueCardSummary, 350);
    await pumpUi(tester);
    expect(dueCardSummary, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('planner rejects malformed task durations at storage boundary', (
    tester,
  ) async {
    final store = await EducationStore.open();
    await expectLater(
      store.addTask({
        'id': 'legacy-task',
        'title': 'کار قدیمی',
        'minutes': 'نامعتبر',
        'done': false,
      }),
      throwsA(isA<LocalDataException>()),
    );
    expect(store.tasks, isEmpty);
  });

  test('learning coach handles malformed legacy task durations', () {
    final plan = buildLearningCoachPlan(
      exams: const [],
      tasks: [
        {
          'id': 'legacy-overdue',
          'title': 'کار عقب‌افتاده',
          'minutes': 'نامعتبر',
          'dueDate': '2026-11-18',
          'done': false,
        },
        {
          'id': 'legacy-overdue-2',
          'title': 'کار دوم',
          'minutes': 15,
          'dueDate': '2026-11-18',
          'done': false,
        },
      ],
      cards: const [],
      deadlines: const [],
      now: DateTime(2026, 11, 19),
    );
    expect(plan.steps, isNotEmpty);
    expect(plan.steps.first.kind, 'overdue');
  });
}

class _TrackingHttpClient extends http.BaseClient {
  bool closed = false;
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (closed) throw StateError('shared client was closed');
    calls++;
    final body = jsonEncode({
      'choices': [
        {
          'message': {'content': 'پاسخ آزمایشی'},
        },
      ],
    });
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  @override
  void close() {
    closed = true;
  }
}
