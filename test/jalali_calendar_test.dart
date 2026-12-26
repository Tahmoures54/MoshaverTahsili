import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/jalali_calendar.dart';

void main() {
  group('Jalali calendar conversion', () {
    test('converts the current winter date to the Solar Hijri calendar', () {
      final date = JalaliDate.fromGregorian(DateTime(2026, 12, 26));

      expect(date.year, 1405);
      expect(date.month, 10);
      expect(date.day, 5);
      expect(formatJalaliDate(DateTime(2026, 12, 26)), '۵ دی ۱۴۰۵');
    });

    test('keeps Nowruz boundary dates accurate', () {
      final lastDay = JalaliDate.fromGregorian(DateTime(2025, 3, 20));
      final newYear = JalaliDate.fromGregorian(DateTime(2025, 3, 21));

      expect(lastDay.compact, '۱۴۰۳/۱۲/۳۰');
      expect(newYear.compact, '۱۴۰۴/۰۱/۰۱');
      expect(lastDay.toGregorian(), DateTime(2025, 3, 20));
      expect(newYear.toGregorian(), DateTime(2025, 3, 21));
    });

    test('calculates leap-year Esfand length', () {
      expect(JalaliDate.daysInMonth(1403, 12), 30);
      expect(JalaliDate.daysInMonth(1404, 12), 29);
    });
  });
}
