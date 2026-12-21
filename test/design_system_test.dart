import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/ui.dart';

void main() {
  test('shared design system keeps primary controls touch friendly', () {
    final theme = buildAppTheme();
    final filled = theme.filledButtonTheme.style!.minimumSize!.resolve({})!.height;
    final outlined =
        theme.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height;
    final textButton =
        theme.textButtonTheme.style!.minimumSize!.resolve({})!.height;

    expect(theme.colorScheme.primary, const Color(0xFF087F79));
    expect(theme.colorScheme.onPrimary, Colors.white);
    expect(theme.textTheme.bodyLarge?.fontSize, 16);
    expect(theme.textTheme.bodyMedium?.fontSize, 15);
    expect(theme.textTheme.bodySmall?.fontSize, 14);
    expect(theme.textTheme.labelSmall?.fontSize, 13);
    expect(filled, 52);
    expect(outlined, 50);
    expect(textButton, 48);
  });
}
