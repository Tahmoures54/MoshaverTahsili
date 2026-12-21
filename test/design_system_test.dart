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

      expect(theme.colorScheme.primary, const Color(0xFF087F79));
      expect(theme.colorScheme.onPrimary, Colors.white);
      expect(
        _contrastRatio(theme.colorScheme.onPrimary, theme.colorScheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(theme.textTheme.bodyLarge?.fontSize, 16);
      expect(theme.textTheme.bodyMedium?.fontSize, 15);
      expect(theme.textTheme.bodySmall?.fontSize, 14);
      expect(theme.textTheme.labelSmall?.fontSize, 13);
      expect(buttonStyle.minimumSize!.resolve({})!.height, 52);
      expect(buttonStyle.foregroundColor!.resolve({}), Colors.white);
      expect(
        theme.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height,
        50,
      );
      expect(
        theme.textButtonTheme.style!.minimumSize!.resolve({})!.height,
        48,
      );
    },
  );

  testWidgets('content components fit narrow screens with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 720),
            textScaler: TextScaler.linear(2),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    SimorghSectionTitle(
                      title: 'مسیر یادگیری امروز',
                      subtitle: 'برنامه پیشنهادی یادگیری',
                    ),
                    NoticeCard(
                      text: 'برای یادگیری بهتر، این مبحث را مرور کن.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('مسیر یادگیری امروز'), findsOneWidget);
    expect(find.byType(NoticeCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
