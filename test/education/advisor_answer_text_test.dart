import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/advisor_answer_text.dart';

void main() {
  testWidgets(
    'assistant answers keep headings, bullets and emphasis selectable',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdvisorAnswerText(
              text:
                  '# نکته اصلی\n\nاین یک **مفهوم مهم** است.\n- گام اول\n- گام دوم',
              style: const TextStyle(fontSize: 15),
              accent: Colors.teal,
              muted: Colors.blueGrey,
            ),
          ),
        ),
      );

      expect(find.byType(SelectionArea), findsOneWidget);
      final answer = tester.widget<Text>(
        find.byWidgetPredicate(
          (widget) => widget is Text && widget.textSpan != null,
        ),
      );
      final rendered = answer.textSpan!.toPlainText();

      expect(rendered, contains('نکته اصلی'));
      expect(rendered, contains('مفهوم مهم'));
      expect(rendered, contains('گام اول'));
      expect(rendered, contains('گام دوم'));
      expect(tester.takeException(), isNull);
    },
  );
}
