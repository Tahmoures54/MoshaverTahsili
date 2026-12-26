import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/ui.dart';

double _contrastRatio(Color foreground, Color background) {
  double luminance(Color color) {
    final red = color.r;
    final green = color.g;
    final blue = color.b;

    double linearize(double channel) => channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

    return 0.2126 * linearize(red) +
        0.7152 * linearize(green) +
        0.0722 * linearize(blue);
  }

  final values = [luminance(foreground), luminance(background)]..sort();
  return (values[1] + 0.05) / (values[0] + 0.05);
}

void main() {
  test(
    'shared design system keeps primary controls readable and touch friendly',
    () {
      final theme = buildAppTheme();
      final buttonStyle = theme.filledButtonTheme.style!;

      expect(theme.colorScheme.primary, const Color(0xFF087F86));
      expect(theme.colorScheme.secondary, const Color(0xFF18A7B2));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF2FAFC));
      expect(theme.cardTheme.color, Colors.white);
      expect(theme.colorScheme.onPrimary, Colors.white);
      expect(
        _contrastRatio(theme.colorScheme.onPrimary, theme.colorScheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(theme.textTheme.bodyLarge?.fontSize, 17);
      expect(theme.textTheme.bodyMedium?.fontSize, 16);
      expect(theme.textTheme.bodySmall?.fontSize, 15);
      expect(theme.textTheme.labelSmall?.fontSize, 13);
      expect(buttonStyle.minimumSize!.resolve({})!.height, 56);
      expect(buttonStyle.foregroundColor!.resolve({}), Colors.white);
    },
  );

  testWidgets('Simorgh mascot is accessible', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SimorghMark(size: 72))),
    );

    expect(find.bySemanticsLabel('نشان زنده سیمرغ'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SimorghMark), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
