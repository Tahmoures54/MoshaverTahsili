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
      final outlinedHeight =
          theme.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height;
      final textButtonHeight =
          theme.textButtonTheme.style!.minimumSize!.resolve({})!.height;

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
      expect(outlinedHeight, 50);
      expect(textButtonHeight, 48);
    },
  );
}
