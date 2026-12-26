import 'package:flutter/material.dart';

const jalaliMonthNames = <String>[
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

const _jalaliWeekdayNames = <String>[
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
  'شنبه',
  'یکشنبه',
];

String _persianDigits(String value) {
  const english = '0123456789';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < english.length; i++) {
    value = value.replaceAll(english[i], persian[i]);
  }
  return value;
}

class JalaliDate {
  const JalaliDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  static JalaliDate fromGregorian(DateTime date) {
    final gy = date.year;
    final gm = date.month;
    final gd = date.day;
    const monthDays = <int>[
      0,
      31,
      59,
      90,
      120,
      151,
      181,
      212,
      243,
      273,
      304,
      334,
    ];

    final gy2 = gm > 2 ? gy + 1 : gy;
    var days =
        355666 +
        365 * gy +
        (gy2 + 3) ~/ 4 -
        (gy2 + 99) ~/ 100 +
        (gy2 + 399) ~/ 400 +
        gd +
        monthDays[gm - 1];

    var jy = -1595 + 33 * (days ~/ 12053);
    days %= 12053;
    jy += 4 * (days ~/ 1461);
    days %= 1461;

    if (days > 365) {
      jy += (days - 1) ~/ 365;
      days = (days - 1) % 365;
    }

    final jm = days < 186 ? 1 + days ~/ 31 : 7 + (days - 186) ~/ 30;
    final jd = days < 186 ? 1 + days % 31 : 1 + (days - 186) % 30;
    return JalaliDate(jy, jm, jd);
  }

  DateTime toGregorian() => jalaliToGregorian(year, month, day);

  static int daysInMonth(int year, int month) {
    if (month < 1 || month > 12) {
      throw ArgumentError.value(month, 'month');
    }
    if (month <= 6) return 31;
    if (month <= 11) return 30;
    final thisNewYear = jalaliToGregorian(year, 1, 1);
    final nextNewYear = jalaliToGregorian(year + 1, 1, 1);
    return nextNewYear.difference(thisNewYear).inDays == 366 ? 30 : 29;
  }

  String get compact =>
      '${_persianDigits(year.toString())}/'
      '${_persianDigits(month.toString().padLeft(2, '0'))}/'
      '${_persianDigits(day.toString().padLeft(2, '0'))}';
}

/// Converts a Jalali date to a local Gregorian date without time-zone drift.
DateTime jalaliToGregorian(int year, int month, int day) {
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > JalaliDate.daysInMonth(year, month)) {
    throw ArgumentError('Invalid Jalali date: $year/$month/$day');
  }

  final jy = year + 1595;
  var days = -355668 + 365 * jy + (jy ~/ 33) * 8 + ((jy % 33 + 3) ~/ 4) + day;

  if (month < 7) {
    days += (month - 1) * 31;
  } else {
    days += (month - 7) * 30 + 186;
  }

  var gy = 400 * (days ~/ 146097);
  days %= 146097;

  if (days > 36524) {
    gy += 100 * ((days - 1) ~/ 36524);
    days %= 36524;
    if (days >= 365) days++;
  }

  gy += 4 * (days ~/ 1461);
  days %= 1461;

  if (days > 365) {
    gy += (days - 1) ~/ 365;
    days = (days - 1) % 365;
  }

  var gd = days + 1;
  final monthLengths = <int>[
    31,
    _isGregorianLeapYear(gy) ? 29 : 28,
    31,
    30,
    31,
    30,
    31,
    31,
    30,
    31,
    30,
    31,
  ];
  var gm = 1;
  while (gm <= 12 && gd > monthLengths[gm - 1]) {
    gd -= monthLengths[gm - 1];
    gm++;
  }
  return DateTime(gy, gm, gd);
}

bool _isGregorianLeapYear(int year) =>
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

String formatJalaliMonth(DateTime date) {
  final jalali = JalaliDate.fromGregorian(date);
  return '${jalaliMonthNames[jalali.month - 1]} ${_persianDigits(jalali.year.toString())}';
}

String formatJalaliDate(
  DateTime date, {
  bool includeWeekday = false,
  bool includeYear = true,
}) {
  final jalali = JalaliDate.fromGregorian(date);
  final dateText = includeYear
      ? '${jalali.day} ${jalaliMonthNames[jalali.month - 1]} ${jalali.year}'
      : '${jalali.day} ${jalaliMonthNames[jalali.month - 1]}';
  final text = _persianDigits(dateText);
  if (!includeWeekday) return text;
  return '${_jalaliWeekdayNames[date.weekday - 1]}، $text';
}

Future<DateTime?> showJalaliDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String helpText = 'انتخاب تاریخ',
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (_) => _JalaliDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
    ),
  );
}

class _JalaliDatePickerDialog extends StatefulWidget {
  const _JalaliDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.helpText,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String helpText;

  @override
  State<_JalaliDatePickerDialog> createState() =>
      _JalaliDatePickerDialogState();
}

class _JalaliDatePickerDialogState extends State<_JalaliDatePickerDialog> {
  late int year;
  late int month;
  late int day;
  late final JalaliDate first;
  late final JalaliDate last;

  @override
  void initState() {
    super.initState();
    final initial = JalaliDate.fromGregorian(widget.initialDate);
    first = JalaliDate.fromGregorian(widget.firstDate);
    last = JalaliDate.fromGregorian(widget.lastDate);
    year = initial.year;
    month = initial.month;
    day = initial.day;
  }

  bool _monthAtOrAfter(JalaliDate a, JalaliDate b) =>
      a.year > b.year || (a.year == b.year && a.month >= b.month);

  bool _monthAtOrBefore(JalaliDate a, JalaliDate b) =>
      a.year < b.year || (a.year == b.year && a.month <= b.month);

  void _moveMonth(int delta) {
    var nextYear = year;
    var nextMonth = month + delta;
    if (nextMonth < 1) {
      nextYear--;
      nextMonth = 12;
    } else if (nextMonth > 12) {
      nextYear++;
      nextMonth = 1;
    }
    final next = JalaliDate(nextYear, nextMonth, 1);
    if (!_monthAtOrAfter(next, first) || !_monthAtOrBefore(next, last)) {
      return;
    }
    setState(() {
      year = nextYear;
      month = nextMonth;
      day = day.clamp(1, JalaliDate.daysInMonth(year, month)).toInt();
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstGregorian = jalaliToGregorian(year, month, 1);
    // Persian weeks begin on Saturday; DateTime.weekday uses Monday = 1.
    final leading = (firstGregorian.weekday + 1) % 7;
    final count = JalaliDate.daysInMonth(year, month);
    final selected = JalaliDate(year, month, day);
    final selectedDate = selected.toGregorian();
    final isSelectedAllowed =
        !selectedDate.isBefore(widget.firstDate) &&
        !selectedDate.isAfter(widget.lastDate);
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(widget.helpText),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'ماه قبل',
                  onPressed:
                      _monthAtOrAfter(
                        JalaliDate(year, month, 1),
                        JalaliDate(first.year, first.month, 1),
                      )
                      ? () => _moveMonth(-1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
                Expanded(
                  child: Text(
                    '${jalaliMonthNames[month - 1]} ${_persianDigits(year.toString())}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'ماه بعد',
                  onPressed:
                      _monthAtOrBefore(
                        JalaliDate(year, month, 1),
                        JalaliDate(last.year, last.month, 1),
                      )
                      ? () => _moveMonth(1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                Expanded(
                  child: Center(
                    child: Text(
                      'ش',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'ی',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'د',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'س',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'چ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'پ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'ج',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (var i = 0; i < leading; i++) const SizedBox.shrink(),
                for (var value = 1; value <= count; value++)
                  _buildDay(value, theme),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatJalaliDate(selectedDate, includeWeekday: true),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: isSelectedAllowed
              ? () => Navigator.pop(context, selectedDate)
              : null,
          child: const Text('تأیید'),
        ),
      ],
    );
  }

  Widget _buildDay(int value, ThemeData theme) {
    final date = jalaliToGregorian(year, month, value);
    final disabled =
        date.isBefore(widget.firstDate) || date.isAfter(widget.lastDate);
    final selected = value == day;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: disabled ? null : () => setState(() => day = value),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary : null,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          _persianDigits(value.toString()),
          style: TextStyle(
            color: selected
                ? theme.colorScheme.onPrimary
                : disabled
                ? theme.disabledColor
                : theme.colorScheme.onSurface,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
