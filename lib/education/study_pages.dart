import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'education_store.dart';
import 'jalali_calendar.dart';
import 'learning_engine.dart';
import 'mastery_estimator.dart';
import 'offline_quiz_page.dart';
import 'ui.dart';

const simorghStudyDownloadUrl = 'https://cafebazaar.ir/app/ir.moshaver.tahsili';

int _idSequence = 0;

/// Creates a readable, collision-resistant ID within this Dart isolate.
/// The timestamp also makes collisions unlikely across normal app restarts.
String newId(String prefix) {
  _idSequence++;
  return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$_idSequence';
}

const int _maxTaskMinutes = 1440;

int _safeTaskMinutes(Map<String, dynamic> task) {
  final value = task['minutes'];

  if (value is num && value.isFinite && value >= 0) {
    return value.clamp(0, _maxTaskMinutes).toInt();
  }

  final parsed = int.tryParse(digitsToEnglish(value?.toString() ?? '').trim());

  if (parsed == null || parsed < 0) return 0;

  return parsed.clamp(0, _maxTaskMinutes).toInt();
}

String _safeLabel(Object? value, {String fallback = 'بدون عنوان'}) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'null' ? fallback : text;
}

String _recordId(Map<String, dynamic> record) {
  final id = record['id']?.toString().trim() ?? '';
  return id == 'null' ? '' : id;
}

DateTime? _parseDate(Object? value) {
  if (value is DateTime) return value;

  final text = value?.toString().trim() ?? '';
  if (text.isEmpty || text == 'null') return null;

  return DateTime.tryParse(text);
}

DateTime? _calendarDate(Object? value) {
  if (value is DateTime) return DateTime(value.year, value.month, value.day);
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty || text == 'null') return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match != null) {
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }
  final parsed = DateTime.tryParse(text);
  return parsed == null
      ? null
      : DateTime(parsed.year, parsed.month, parsed.day);
}

String _formatDate(Object? value) {
  final date = _calendarDate(value);
  if (date == null) return 'بدون تاریخ';
  return formatJalaliDate(date);
}

/// Maps flashcard topic evidence to a task subject when the card has one.
/// Legacy cards without a subject remain usable when topic and subject match.
Map<String, double> _topicScoresBySubject({
  required List<Map<String, dynamic>> cards,
  required List<TopicMastery> evidence,
}) {
  final subjectsByTopic = <String, Set<String>>{};

  String normalize(String value) => value
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  for (final card in cards) {
    final topic = normalize(_safeLabel(card['topic'], fallback: ''));
    final subject = normalize(_safeLabel(card['subject'], fallback: ''));
    if (topic.isNotEmpty && subject.isNotEmpty) {
      subjectsByTopic.putIfAbsent(topic, () => <String>{}).add(subject);
    }
  }

  final weightedTotals = <String, double>{};
  final weights = <String, double>{};

  for (final item in evidence) {
    final topic = normalize(item.topic);
    final candidates = subjectsByTopic[topic];
    // Conflicting topic-to-subject labels are ambiguous; do not guess.
    final subject = candidates != null && candidates.length == 1
        ? candidates.single
        : topic;
    final weight = item.effectiveEvidence > 0 ? item.effectiveEvidence : 1.0;
    weightedTotals[subject] =
        (weightedTotals[subject] ?? 0) + item.estimate * weight;
    weights[subject] = (weights[subject] ?? 0) + weight;
  }

  return {
    for (final entry in weightedTotals.entries)
      entry.key: entry.value / weights[entry.key]!,
  };
}

Future<bool> _confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'حذف',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message, style: const TextStyle(height: 1.7)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('انصراف'),
        ),
        FilledButton.tonal(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );

  return result == true;
}

class PlannerPage extends StatefulWidget {
  const PlannerPage({super.key, required this.store, required this.changed});

  final EducationStore store;
  final VoidCallback changed;

  @override
  State<PlannerPage> createState() => _PlannerPageState();
}

class _PlannerPageState extends State<PlannerPage> {
  static const dailyChoices = [30, 60, 90, 120, 150, 180, 240];

  bool saving = false;
  DateTime selectedCalendarDate = DateTime.now();

  Future<void> mutate(Future<void> Function() action) async {
    if (!mounted || saving) return;

    setState(() => saving = true);

    try {
      await action();

      if (mounted) {
        widget.changed();
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, friendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  int get dailyMinutes {
    final value = widget.store.profile?['dailyMinutes'];

    final parsed = value is num
        ? (value.isFinite ? value.toInt() : null)
        : int.tryParse(digitsToEnglish(value?.toString() ?? '').trim());

    return parsed != null && dailyChoices.contains(parsed) ? parsed : 120;
  }

  Future<void> add() async {
    if (saving) return;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _TaskDialog(),
    );

    if (result == null || !mounted) return;

    final title = result['title']?.trim() ?? '';
    final subject = result['subject']?.trim() ?? '';
    final minutes = int.tryParse(
      digitsToEnglish(result['minutes'] ?? '').trim(),
    );

    if (title.isEmpty ||
        minutes == null ||
        minutes < 1 ||
        minutes > _maxTaskMinutes) {
      showMessage(context, 'اطلاعات برنامه معتبر نیست. دوباره تلاش کن.');
      return;
    }

    final dueDate = _parseDate(result['dueDate']);
    if (dueDate == null) {
      showMessage(context, 'تاریخ برنامه معتبر نیست.');
      return;
    }
    final now = DateTime.now();

    await mutate(
      () => widget.store.addTask({
        'id': newId('task'),
        'title': title,
        'subject': subject.isEmpty ? 'عمومی' : subject,
        'minutes': minutes,
        'done': false,
        'dueDate': isoDay(dueDate),
        'createdAt': now.toIso8601String(),
      }),
    );
  }

  Future<void> editTask(Map<String, dynamic> task) async {
    if (saving) return;
    final id = _recordId(task);
    if (id.isEmpty) {
      showMessage(context, 'شناسه برنامه معتبر نیست.');
      return;
    }

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _TaskDialog(initialTask: task),
    );
    if (result == null || !mounted) return;

    final title = result['title']?.trim() ?? '';
    final subject = result['subject']?.trim() ?? '';
    final minutes = int.tryParse(
      digitsToEnglish(result['minutes'] ?? '').trim(),
    );
    final dueDate = _parseDate(result['dueDate']);
    if (title.isEmpty ||
        minutes == null ||
        minutes < 1 ||
        minutes > _maxTaskMinutes ||
        dueDate == null) {
      showMessage(context, 'اطلاعات برنامه معتبر نیست. دوباره بررسی کن.');
      return;
    }

    await mutate(
      () => widget.store.updateTask(id, {
        'title': title,
        'subject': subject.isEmpty ? 'عمومی' : subject,
        'minutes': minutes,
        'dueDate': isoDay(dueDate),
      }),
    );
  }

  Future<void> addDeadline() async {
    if (saving) return;

    final subject = await showDialog<String>(
      context: context,
      builder: (_) => const _DeadlineDialog(),
    );

    if (subject == null || !mounted) return;

    final normalizedSubject = subject.trim();

    if (normalizedSubject.isEmpty) {
      showMessage(context, 'نام درس را بنویس.');
      return;
    }

    final now = DateTime.now();

    final picked = await showJalaliDatePicker(
      context,
      initialDate: now,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'تاریخ امتحان',
    );

    if (picked == null || !mounted) return;

    await mutate(
      () => widget.store.addDeadline({
        'id': newId('deadline'),
        'subject': normalizedSubject,
        'date': isoDay(picked),
      }),
    );
  }

  Future<void> deleteDeadline(Map<String, dynamic> deadline) async {
    if (saving) return;

    final subject = _safeLabel(deadline['subject'], fallback: 'این امتحان');

    final confirmed = await _confirmDelete(
      context,
      title: 'حذف امتحان',
      message: '«$subject» از فهرست امتحان‌ها حذف شود؟',
    );

    if (!confirmed || !mounted) return;

    final id = _recordId(deadline);

    if (id.isEmpty) {
      showMessage(context, 'شناسه امتحان معتبر نیست.');
      return;
    }

    await mutate(() => widget.store.deleteDeadline(id));
  }

  Future<void> deleteTask(Map<String, dynamic> task) async {
    if (saving) return;

    final title = _safeLabel(task['title'], fallback: 'این برنامه');

    final confirmed = await _confirmDelete(
      context,
      title: 'حذف برنامه',
      message: 'برنامه «$title» حذف شود؟ این کار قابل بازگشت نیست.',
    );

    if (!confirmed || !mounted) return;

    final id = _recordId(task);

    if (id.isEmpty) {
      showMessage(context, 'شناسه برنامه معتبر نیست.');
      return;
    }

    await mutate(() => widget.store.deleteTask(id));
  }

  Future<void> setDailyMinutes(int minutes) {
    if (!dailyChoices.contains(minutes)) {
      return Future<void>.value();
    }

    return mutate(
      () => widget.store.saveProfile({
        ...?widget.store.profile,
        'dailyMinutes': minutes,
      }),
    );
  }

  Future<void> smartPlan() async {
    if (saving) return;

    final now = DateTime.now();
    final topicEvidence = estimateTopicMastery(widget.store.cards, now: now);
    final topicScores = _topicScoresBySubject(
      cards: widget.store.cards,
      evidence: topicEvidence,
    );

    final plan = buildAdaptivePlan(
      tasks: widget.store.tasks,
      exams: widget.store.exams,
      deadlines: widget.store.deadlines,
      today: now,
      dailyMinutes: dailyMinutes,
      restWeekdays: const {DateTime.friday},
      topicMastery: topicScores,
    );

    if (!mounted) return;

    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => _PlanReportDialog(plan: plan),
    );

    if (accepted != true || !mounted) return;

    await mutate(
      () => widget.store.applyPlanDates(
        plan.assignments,
        changes: plan.changes,
        now: DateTime.now(),
      ),
    );
  }

  List<Widget> _taskSection(
    String title,
    List<Map<String, dynamic>> items,
    IconData icon,
  ) {
    if (items.isEmpty) return const [];
    items.sort((a, b) => taskSortDate(a).compareTo(taskSortDate(b)));
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Row(
          children: [
            Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              faNumber(items.length),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      for (final task in items)
        Card(
          child: Row(
            children: [
              Checkbox(
                value: task['done'] == true,
                onChanged: saving || _recordId(task).isEmpty
                    ? null
                    : (_) => mutate(
                        () => widget.store.toggleTask(_recordId(task)),
                      ),
              ),
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _safeLabel(task['title']),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: task['done'] == true
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Text(
                    '${_safeLabel(task['subject'], fallback: 'عمومی')} · '
                    '${faNumber(_safeTaskMinutes(task))} دقیقه · '
                    '${_formatDate(task['dueDate'])}',
                  ),
                ),
              ),
              PopupMenuButton<String>(
                key: ValueKey('task_actions_${_recordId(task)}'),
                enabled: !saving,
                tooltip: 'عملیات برنامه',
                onSelected: (action) {
                  if (action == 'edit') editTask(task);
                  if (action == 'delete') deleteTask(task);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                  PopupMenuItem(value: 'delete', child: Text('حذف')),
                ],
              ),
            ],
          ),
        ),
    ];
  }

  void _changeCalendarMonth(int delta) {
    final current = JalaliDate.fromGregorian(selectedCalendarDate);
    var year = current.year;
    var month = current.month + delta;
    if (month < 1) {
      year--;
      month = 12;
    } else if (month > 12) {
      year++;
      month = 1;
    }
    final day = current.day.clamp(1, JalaliDate.daysInMonth(year, month));
    setState(() {
      selectedCalendarDate = jalaliToGregorian(year, month, day);
    });
  }

  List<Map<String, dynamic>> _tasksForCalendarDate(
    List<Map<String, dynamic>> tasks,
    DateTime date,
  ) {
    final key = isoDay(date);
    return tasks.where((task) {
      if (task['done'] == true) {
        final completed = _calendarDate(task['completedAt']);
        if (completed != null) return isoDay(completed) == key;
      }
      final due = task['dueDate']?.toString() ?? '';
      return due.length >= 10 && due.substring(0, 10) == key;
    }).toList();
  }

  Widget _monthCalendar(List<Map<String, dynamic>> tasks) {
    final selected = DateTime(
      selectedCalendarDate.year,
      selectedCalendarDate.month,
      selectedCalendarDate.day,
    );
    final jalaliMonth = JalaliDate.fromGregorian(selected);
    final firstDay = jalaliToGregorian(jalaliMonth.year, jalaliMonth.month, 1);
    final leading = (firstDay.weekday + 1) % 7;
    final selectedTasks = _tasksForCalendarDate(tasks, selected);
    final selectedMinutes = selectedTasks.fold<int>(
      0,
      (sum, task) => sum + _safeTaskMinutes(task),
    );
    const weekdayLabels = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تقویم شمسی',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'ماه قبل',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _changeCalendarMonth(-1),
                  icon: const Icon(Icons.chevron_right),
                ),
                Text(
                  formatJalaliMonth(firstDay),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  tooltip: 'ماه بعد',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _changeCalendarMonth(1),
                  icon: const Icon(Icons.chevron_left),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () =>
                    setState(() => selectedCalendarDate = DateTime.now()),
                child: const Text('رفتن به امروز'),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final label in weekdayLabels)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 0.92,
              children: [
                for (var index = 0; index < 42; index++)
                  _monthDayCell(
                    firstDay.add(Duration(days: index - leading)),
                    jalaliMonth,
                    tasks,
                    selected,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'برنامه ' +
                  formatJalaliDate(selected, includeWeekday: true) +
                  ': ' +
                  faNumber(selectedTasks.length) +
                  ' کار · ' +
                  faNumber(selectedMinutes) +
                  ' دقیقه',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _monthDayCell(
    DateTime date,
    JalaliDate visibleMonth,
    List<Map<String, dynamic>> tasks,
    DateTime selected,
  ) {
    final jalali = JalaliDate.fromGregorian(date);
    final inMonth =
        jalali.year == visibleMonth.year && jalali.month == visibleMonth.month;
    final isSelected =
        date.year == selected.year &&
        date.month == selected.month &&
        date.day == selected.day;
    final now = DateTime.now();
    final isToday =
        date.year == now.year && date.month == now.month && date.day == now.day;
    final count = _tasksForCalendarDate(tasks, date).length;
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: formatJalaliDate(date, includeWeekday: true),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => setState(() => selectedCalendarDate = date),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected ? colors.primaryContainer : null,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : isToday
                  ? colors.tertiary
                  : colors.outlineVariant.withValues(alpha: 0.55),
              width: isSelected || isToday ? 1.4 : 0.7,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                faNumber(jalali.day),
                style: TextStyle(
                  fontWeight: isSelected || isToday
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: !inMonth
                      ? colors.onSurfaceVariant.withValues(alpha: 0.45)
                      : isSelected
                      ? colors.onPrimaryContainer
                      : null,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: count > 0
                      ? (isSelected ? colors.primary : colors.tertiary)
                      : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime taskSortDate(Map<String, dynamic> task) =>
      (task['done'] == true ? _parseDate(task['completedAt']) : null) ??
      _parseDate(task['dueDate']) ??
      DateTime.now();

  @override
  Widget build(BuildContext context) {
    final tasks = widget.store.tasks;
    final deadlines = widget.store.deadlines;

    final minutes = tasks.fold<int>(
      0,
      (sum, item) => sum + _safeTaskMinutes(item),
    );

    final completed = tasks.where((task) => task['done'] == true).length;

    final pending = tasks.length - completed;
    final tasksError = widget.store.dataError('edu.tasks');
    final now = DateTime.now();
    final todayKey = isoDay(now);
    String taskDay(Map<String, dynamic> task) {
      if (task['done'] == true) {
        final completedAt = _parseDate(task['completedAt']);
        if (completedAt != null) return isoDay(completedAt);
      }

      final dueDate = _parseDate(task['dueDate']);
      return dueDate == null ? todayKey : isoDay(dueDate);
    }

    final overdueTasks = tasks
        .where(
          (task) =>
              task['done'] != true && taskDay(task).compareTo(todayKey) < 0,
        )
        .toList();
    final todayTasks = tasks
        .where((task) => taskDay(task) == todayKey)
        .toList();
    final upcomingTasks = tasks
        .where(
          (task) =>
              task['done'] != true && taskDay(task).compareTo(todayKey) > 0,
        )
        .toList();
    final completedTasks = tasks
        .where((task) => task['done'] == true && taskDay(task) != todayKey)
        .toList();

    int taskMinutes(List<Map<String, dynamic>> items) =>
        items.fold<int>(0, (sum, task) => sum + _safeTaskMinutes(task));
    final todayCompleted = todayTasks
        .where((task) => task['done'] == true)
        .length;
    final todayPlannedMinutes = taskMinutes(todayTasks);
    final topicEvidence = estimateTopicMastery(widget.store.cards, now: now);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_task_button'),
        heroTag: null,
        onPressed: saving ? null : add,
        icon: const Icon(Icons.add),
        label: const Text('افزودن برنامه'),
      ),
      body: ListView(
        key: const Key('planner_list'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'نمای امروز',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Text(
                        '${faNumber(todayCompleted)} از '
                        '${faNumber(todayTasks.length)} انجام‌شده',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: todayTasks.isEmpty
                        ? 0.0
                        : todayCompleted / todayTasks.length,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    todayTasks.isEmpty
                        ? 'برای امروز برنامه‌ای ثبت نشده است.'
                        : '${faNumber(todayPlannedMinutes)} دقیقه برنامه برای امروز · '
                              '${faNumber(overdueTasks.length)} کار عقب‌افتاده',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${faNumber(minutes)} دقیقه در کل برنامه‌ها · '
                    '${faNumber(completed)} کار تکمیل‌شده · '
                    '${faNumber(pending)} کار باقی‌مانده',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          _monthCalendar(tasks),
          if (tasksError != null) NoticeCard(text: tasksError, warning: true),
          if (topicEvidence.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.insights_outlined),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'مباحث نیازمند مرور',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'این برآورد فقط از پاسخ‌های ثبت‌شده در فلش‌کارت‌هاست؛ '
                      'به‌تنهایی اثبات‌کننده تسلط درسی نیست.',
                      style: TextStyle(fontSize: 12, height: 1.6),
                    ),
                    const SizedBox(height: 8),
                    for (final item in topicEvidence.take(3))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(child: Text(item.topic)),
                            Text(
                              '${faNumber((item.estimate * 100).round())}٪ · '
                              '${item.confidence}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'زمان مطالعه روزانه',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final choice in dailyChoices)
                        ChoiceChip(
                          label: Text('${faNumber(choice)} دقیقه'),
                          selected: dailyMinutes == choice,
                          onSelected: saving
                              ? null
                              : (_) => setDailyMinutes(choice),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: saving ? null : smartPlan,
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      label: const Text('ساخت برنامه هوشمند'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'جمعه‌ها روز استراحت است. برنامه با توجه به '
                    'نمره‌های ثبت‌شده، شواهد مرور فلش‌کارت، امتحان‌های '
                    'پیش‌رو و موعد کارها پیشنهاد می‌شود. '
                    'پیش از اعمال، تغییرها را بررسی می‌کنی.',
                    style: TextStyle(fontSize: 12.5, height: 1.7),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'امتحان‌های پیش‌رو',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: saving ? null : addDeadline,
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('ثبت امتحان'),
                      ),
                    ],
                  ),
                  if (deadlines.isEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                      child: Text('امتحانی ثبت نشده است.'),
                    ),
                  for (final deadline in deadlines)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(
                        _safeLabel(deadline['subject'], fallback: 'درس نامشخص'),
                      ),
                      subtitle: Text('تاریخ: ${_formatDate(deadline['date'])}'),
                      trailing: IconButton(
                        tooltip: 'حذف امتحان',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: saving
                            ? null
                            : () => deleteDeadline(deadline),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (tasks.isEmpty)
            const EmptyState(
              title: 'از یک قدم کوچک شروع کنیم',
              subtitle: 'اولین کار درسی‌ات را اضافه کن و پس از انجام، تیک بزن.',
              icon: Icons.event_note,
            ),
          ..._taskSection(
            'عقب‌افتاده‌ها',
            overdueTasks,
            Icons.warning_amber_outlined,
          ),
          ..._taskSection('برنامه امروز', todayTasks, Icons.today_outlined),
          ..._taskSection(
            'روزهای آینده',
            upcomingTasks,
            Icons.calendar_month_outlined,
          ),
          ..._taskSection(
            'انجام‌شده‌ها',
            completedTasks,
            Icons.check_circle_outline,
          ),
        ],
      ),
    );
  }
}

class _DeadlineDialog extends StatefulWidget {
  const _DeadlineDialog();

  @override
  State<_DeadlineDialog> createState() => _DeadlineDialogState();
}

class _DeadlineDialogState extends State<_DeadlineDialog> {
  final form = GlobalKey<FormState>();
  final subject = TextEditingController();

  @override
  void dispose() {
    subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('امتحان پیش‌رو'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: TextFormField(
            controller: subject,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'نام درس'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'نام درس را بنویس.'
                : null,
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState?.validate() == true) {
            Navigator.pop(context, subject.text.trim());
          }
        },
        child: const Text('ادامه'),
      ),
    ],
  );
}

class _PlanReportDialog extends StatelessWidget {
  const _PlanReportDialog({required this.plan});

  final AdaptivePlan plan;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('پیش‌نمایش برنامه هوشمند'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${faNumber(plan.assignments.length)} کار در برنامه بررسی شد.',
            ),
            if (plan.changes.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('تغییری نسبت به تاریخ‌های قبلی لازم نبود.'),
              ),
            for (final change in plan.changes)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      change.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('تاریخ پیشنهادی: ${faNumber(change.newDate)}'),
                    Text(change.reason, style: const TextStyle(height: 1.7)),
                  ],
                ),
              ),
            if (plan.unplacedIds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${faNumber(plan.unplacedIds.length)} کار '
                  'در افق ۱۴ روزه جا نشد. '
                  'می‌توانی حجم کارها را خردتر کنی یا '
                  'زمان مطالعه روزانه را بازبینی کنی.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    height: 1.7,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('فعلاً نه'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('اعمال برنامه'),
      ),
    ],
  );
}

class ExamsPage extends StatefulWidget {
  const ExamsPage({super.key, required this.store, required this.changed});

  final EducationStore store;
  final VoidCallback changed;

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> {
  bool saving = false;

  Future<void> mutate(Future<void> Function() action) async {
    if (!mounted || saving) return;

    setState(() => saving = true);

    try {
      await action();

      if (mounted) {
        widget.changed();
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, friendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> add() async {
    if (saving) return;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _ExamDialog(),
    );

    if (result == null || !mounted) return;

    final score = double.tryParse(
      digitsToEnglish(result['score'] ?? '').trim(),
    );

    final max = double.tryParse(digitsToEnglish(result['max'] ?? '').trim());

    final subject = result['subject']?.trim() ?? '';

    if (subject.isEmpty ||
        score == null ||
        max == null ||
        !score.isFinite ||
        !max.isFinite ||
        max <= 0 ||
        max > 1000 ||
        score < 0 ||
        score > max) {
      showMessage(context, 'اطلاعات نمره معتبر نیست. دوباره بررسی کن.');
      return;
    }

    await mutate(
      () => widget.store.addExam({
        'id': newId('exam'),
        'subject': subject,
        'score': score,
        'max': max,
        'createdAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  Future<void> deleteExam(Map<String, dynamic> exam) async {
    if (saving) return;

    final subject = _safeLabel(exam['subject'], fallback: 'این نتیجه');

    final confirmed = await _confirmDelete(
      context,
      title: 'حذف نتیجه آزمون',
      message: 'نتیجه ثبت‌شده درس «$subject» حذف شود؟',
    );

    if (!confirmed || !mounted) return;

    final id = _recordId(exam);

    if (id.isEmpty) {
      showMessage(context, 'شناسه نتیجه آزمون معتبر نیست.');
      return;
    }

    await mutate(() => widget.store.deleteExam(id));
  }

  @override
  Widget build(BuildContext context) {
    final exams = widget.store.exams;

    final percentages = exams
        .map(examPercentage)
        .whereType<double>()
        .where((value) => value.isFinite)
        .toList();

    final average = percentages.isEmpty
        ? 0.0
        : percentages.reduce((a, b) => a + b) / percentages.length;

    final examsError = widget.store.dataError('edu.exams');

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_exam_button'),
        heroTag: null,
        onPressed: saving ? null : add,
        icon: const Icon(Icons.add),
        label: const Text('ثبت نمره'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('میانگین درصد آزمون‌های معتبر'),
                  const SizedBox(height: 8),
                  Text(
                    percentages.isEmpty
                        ? 'هنوز داده‌ای نداریم'
                        : '${faNumber(average.toStringAsFixed(1))}٪',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: blue,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: (average / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${faNumber(percentages.length)} آزمون '
                    'در محاسبه لحاظ شده است. '
                    'این میانگین، میانگین ساده درصد آزمون‌هاست '
                    'و به‌تنهایی معیار استعداد یا تسلط نیست.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.blueGrey,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const NoticeCard(
            text:
                'نمره‌ها به‌صورت محلی روی گوشی نگهداری می‌شوند. '
                'برای بررسی دقیق‌تر نقاط قوت و بخش‌های نیازمند تمرین، '
                'از خانه بخش «بررسی وضعیت تحصیلی» را باز کن.',
          ),
          Card(
            child: ListTile(
              key: const Key('open_offline_quiz_button'),
              leading: const Icon(Icons.quiz_outlined),
              title: const Text(
                'اجرای آزمون آفلاین',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'تمرین چندگزینه‌ای، مرور پاسخ‌ها و تحلیل مبحث؛ بدون اینترنت',
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: saving
                  ? null
                  : () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => OfflineQuizPage(store: widget.store),
                        ),
                      );
                    },
            ),
          ),
          if (examsError != null) NoticeCard(text: examsError, warning: true),
          if (exams.isEmpty)
            const EmptyState(
              title: 'کارنامه‌ات را کامل کنیم',
              subtitle:
                  'نتیجه اولین آزمون را ثبت کن؛ '
                  'یک نمره، فقط یک شاهد از مسیر یادگیری است.',
              icon: Icons.assessment_outlined,
            ),
          for (final exam in exams)
            Card(
              child: ListTile(
                title: Text(
                  _safeLabel(exam['subject']),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'نمره ${faNumber(exam['score'] ?? '')} '
                  'از ${faNumber(exam['max'] ?? '')}'
                  '${exam['createdAt'] == null ? '' : ' · ${_formatDate(exam['createdAt'].toString().split('T').first)}'}',
                ),
                trailing: IconButton(
                  tooltip: 'حذف نمره',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: saving ? null : () => deleteExam(exam),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

double? examPercentage(Map<String, dynamic> exam) => examPercent(exam);

String buildFlashcardShareText({
  required String question,
  required String answer,
  String topic = '',
}) {
  const prefix = 'فلش‌کارت آموزشی از سیمرغ\n\n';
  const suffix =
      '\n\nسیمرغ؛ همراه هوشمند مسیر موفقیت تحصیلی\n'
      'دریافت برنامه از کافه‌بازار:\n'
      '$simorghStudyDownloadUrl';
  const maximumLength = 4000;
  String limit(String value, int length) {
    final trimmed = value.trim();
    if (trimmed.length <= length) return trimmed;
    return '${trimmed.substring(0, length - 1).trimRight()}…';
  }

  final safeTopic = limit(topic, 120);
  final safeQuestion = limit(question, 1200);
  final questionBlock =
      '${safeTopic.isEmpty ? '' : 'مبحث: $safeTopic\n'}'
      'پرسش: $safeQuestion\n\nپاسخ: ';
  final availableLength =
      (maximumLength - prefix.length - questionBlock.length - suffix.length)
          .clamp(1, maximumLength);
  final content = answer.trim();
  final safeAnswer = content.length > availableLength
      ? '${content.substring(0, availableLength - 1).trimRight()}…'
      : content;
  return '$prefix$questionBlock$safeAnswer$suffix';
}

const String allFlashcardSubjects = 'همه درس‌ها';
const String unassignedFlashcardSubject = 'بدون درس';
String flashcardSubjectOf(Map<String, dynamic> card) {
  final value = card['subject']?.toString().trim() ?? '';
  return value.isEmpty || value == 'null'
      ? unassignedFlashcardSubject
      : value.replaceAll('ي', 'ی').replaceAll('ك', 'ک');
}

List<Map<String, dynamic>> filterFlashcardsBySubject(
  List<Map<String, dynamic>> cards,
  String selectedSubject,
) {
  if (selectedSubject == allFlashcardSubjects) {
    return List<Map<String, dynamic>>.unmodifiable(cards);
  }
  return List<Map<String, dynamic>>.unmodifiable(
    cards.where((card) => flashcardSubjectOf(card) == selectedSubject),
  );
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key, required this.store, required this.changed});

  final EducationStore store;
  final VoidCallback changed;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  String? revealed;
  String selectedSubject = allFlashcardSubjects;
  bool dueOnly = false;
  bool saving = false;

  Future<bool> mutate(Future<void> Function() action) async {
    if (!mounted || saving) return false;

    setState(() => saving = true);

    try {
      await action();

      if (mounted) {
        widget.changed();
      }

      return true;
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, friendlyError(error));
      }

      return false;
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> shareCard(Map<String, dynamic> card) async {
    final text = buildFlashcardShareText(
      question: card['q']?.toString() ?? '',
      answer: card['a']?.toString() ?? '',
      topic: card['topic']?.toString() ?? '',
    );
    try {
      final result = await StudyTipsPage._shareChannel.invokeMethod<bool>(
        'shareText',
        <String, Object>{'text': text},
      );
      if (result == false && mounted) {
        showMessage(
          context,
          'اشتراک‌گذاری در دسترس نیست. از گزینه کپی استفاده کن.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        showMessage(
          context,
          'اشتراک‌گذاری در دسترس نیست. از گزینه کپی استفاده کن.',
        );
      }
    } on PlatformException {
      if (mounted) {
        showMessage(context, 'باز کردن پنجره اشتراک‌گذاری ممکن نشد.');
      }
    } on Object {
      if (mounted) {
        showMessage(context, 'اشتراک‌گذاری فلش‌کارت انجام نشد.');
      }
    }
  }

  Future<void> copyCard(Map<String, dynamic> card) async {
    final text = buildFlashcardShareText(
      question: card['q']?.toString() ?? '',
      answer: card['a']?.toString() ?? '',
      topic: card['topic']?.toString() ?? '',
    );
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        showMessage(context, 'فلش‌کارت و لینک نصب سیمرغ کپی شد.');
      }
    } on Object {
      if (mounted) {
        showMessage(context, 'کپی فلش‌کارت انجام نشد.');
      }
    }
  }

  Future<void> add() async {
    if (saving) return;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _CardDialog(),
    );

    if (result == null || !mounted) return;

    final question = result['q']?.trim() ?? '';
    final answer = result['a']?.trim() ?? '';
    final topic = result['topic']?.trim() ?? '';
    final subject = result['subject']?.trim() ?? '';

    if (question.isEmpty || answer.isEmpty || subject.isEmpty) {
      showMessage(context, 'پرسش، پاسخ و نام درس را کامل کن.');
      return;
    }

    await mutate(
      () => widget.store.addCard({
        'id': newId('card'),
        'q': question,
        'a': answer,
        'topic': topic,
        'subject': subject,
        'interval': 0,
        'ease': 2.5,
        'reps': 0,
        'lapses': 0,
        'dueAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  Future<void> editCard(Map<String, dynamic> card) async {
    if (saving) return;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _CardDialog(card: card),
    );
    if (result == null || !mounted) return;
    final id = _recordId(card);
    final question = result['q']?.trim() ?? '';
    final answer = result['a']?.trim() ?? '';
    final subject = result['subject']?.trim() ?? '';
    if (id.isEmpty || question.isEmpty || answer.isEmpty || subject.isEmpty) {
      showMessage(context, 'پرسش، پاسخ و نام درس باید معتبر باشند.');
      return;
    }
    // Keep the existing review schedule and complete SM-2 history intact.
    final updated = <String, dynamic>{
      ...card,
      'q': question,
      'a': answer,
      'subject': subject,
      'topic': result['topic']?.trim() ?? '',
    };
    final success = await mutate(() => widget.store.updateCard(updated));
    if (mounted && success && revealed == id) setState(() => revealed = null);
  }

  /// SM-2 quality scale: 1 = forgot, 3 = hard, 4 = good, 5 = easy.
  Future<void> review(Map<String, dynamic> card, int quality) async {
    if (saving) return;

    final id = _recordId(card);

    if (id.isEmpty || quality < 0 || quality > 5) {
      showMessage(context, 'اطلاعات مرور فلش‌کارت معتبر نیست.');
      return;
    }

    final success = await mutate(
      () => widget.store.reviewCard(id, quality, DateTime.now()),
    );

    if (mounted && success && revealed == id) {
      setState(() => revealed = null);
    }
  }

  Future<void> deleteCard(Map<String, dynamic> card) async {
    if (saving) return;

    final confirmed = await _confirmDelete(
      context,
      title: 'حذف فلش‌کارت',
      message: 'این فلش‌کارت و سابقه مرور محلی آن حذف شود؟',
    );

    if (!confirmed || !mounted) return;

    final id = _recordId(card);

    if (id.isEmpty) {
      showMessage(context, 'شناسه فلش‌کارت معتبر نیست.');
      return;
    }

    final success = await mutate(() => widget.store.deleteCard(id));

    if (mounted && success && revealed == id) {
      setState(() => revealed = null);
    }
  }

  void revealCard(Map<String, dynamic> card) {
    if (!mounted || saving) return;

    final id = _recordId(card);

    if (id.isEmpty) {
      showMessage(context, 'شناسه فلش‌کارت معتبر نیست.');
      return;
    }

    setState(() => revealed = id);
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.store.cards;
    final now = DateTime.now();
    final due = cards.where((card) => isCardDue(card, now)).length;
    final subjects = cards.map(flashcardSubjectOf).toSet().toList()
      ..sort((a, b) {
        if (a == unassignedFlashcardSubject) return 1;
        if (b == unassignedFlashcardSubject) return -1;
        return a.compareTo(b);
      });
    final filteredCards = filterFlashcardsBySubject(cards, selectedSubject);
    final visibleCards = dueOnly
        ? filteredCards.where((card) => isCardDue(card, now)).toList()
        : filteredCards;
    final cardsError = widget.store.dataError('edu.cards');

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: saving ? null : add,
        icon: const Icon(Icons.add),
        label: const Text('ساخت فلش‌کارت'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.style_rounded, color: teal),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'مرور فلش‌کارت‌ها',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${faNumber(cards.length)} کارت · ${faNumber(due)} آماده مرور',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (due > 0)
                    FilledButton.tonal(
                      onPressed: saving
                          ? null
                          : () => setState(() {
                              dueOnly = true;
                              selectedSubject = allFlashcardSubjects;
                            }),
                      child: const Text('شروع مرور'),
                    ),
                ],
              ),
            ),
          ),
          if (cardsError != null) NoticeCard(text: cardsError, warning: true),
          if (cards.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'فیلتر بر اساس درس',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final subject in [allFlashcardSubjects, ...subjects])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        key: ValueKey('flashcard-subject-$subject'),
                        label: Text(
                          subject == allFlashcardSubjects
                              ? '$subject (${faNumber(cards.length)})'
                              : '$subject (${faNumber(cards.where((item) => flashcardSubjectOf(item) == subject).length)})',
                        ),
                        selected: selectedSubject == subject,
                        onSelected: saving
                            ? null
                            : (_) => setState(() {
                                selectedSubject = subject;
                                revealed = null;
                              }),
                      ),
                    ),
                ],
              ),
            ),
            Row(
              children: [
                const Spacer(),
                FilterChip(
                  key: const Key('flashcard_due_filter'),
                  avatar: const Icon(Icons.schedule, size: 17),
                  label: const Text('آماده مرور'),
                  selected: dueOnly,
                  onSelected: saving
                      ? null
                      : (value) => setState(() {
                          dueOnly = value;
                          revealed = null;
                        }),
                ),
              ],
            ),
          ],

          if (cards.isEmpty)
            const EmptyState(
              title: 'یادگیری را ماندگار کنیم',
              subtitle:
                  'یک پرسش و پاسخ کوتاه بساز '
                  'و در فاصله‌های مناسب مرور کن.',
              icon: Icons.style_outlined,
            ),
          for (final card in visibleCards)
            _FlashcardTile(
              key: _recordId(card).isEmpty
                  ? ObjectKey(card)
                  : ValueKey<String>(_recordId(card)),
              card: card,
              isRevealed: revealed != null && revealed == _recordId(card),
              saving: saving,
              onReveal: () => revealCard(card),
              onReview: (quality) => review(card, quality),
              onDelete: () => deleteCard(card),
              onEdit: () => editCard(card),
              onShare: () => shareCard(card),
              onCopy: () => copyCard(card),
            ),
        ],
      ),
    );
  }
}

class _FlashcardTile extends StatelessWidget {
  const _FlashcardTile({
    super.key,
    required this.card,
    required this.isRevealed,
    required this.saving,
    required this.onReveal,
    required this.onReview,
    required this.onDelete,
    required this.onEdit,
    required this.onShare,
    required this.onCopy,
  });

  final Map<String, dynamic> card;
  final bool isRevealed;
  final bool saving;
  final VoidCallback onReveal;
  final ValueChanged<int> onReview;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final VoidCallback onShare;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final due = isCardDue(card, DateTime.now());
    final topic = _safeLabel(card['topic'], fallback: '');
    final dueAt = _parseDate(card['dueAt']);
    final hasValidId = _recordId(card).isNotEmpty;
    final canReview = !saving && hasValidId;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: teal.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    flashcardSubjectOf(card),
                    style: const TextStyle(
                      color: teal,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (topic.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      topic,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.blueGrey,
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SelectableText(
                    _safeLabel(card['q']),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      height: 1.7,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  due ? Icons.notifications_active_outlined : Icons.schedule,
                  size: 19,
                  color: due ? teal : Colors.blueGrey,
                ),
              ],
            ),
            if (topic.isNotEmpty || due || dueAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  [
                    if (topic.isNotEmpty) topic,
                    if (due)
                      'آماده مرور'
                    else if (dueAt != null)
                      'مرور بعدی: '
                          '${_formatDate(dueAt.toLocal().toIso8601String().split('T').first)}',
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Colors.blueGrey,
                  ),
                ),
              ),
            if (isRevealed) ...[
              const Divider(height: 24),
              SelectableText(
                _safeLabel(card['a']),
                style: const TextStyle(height: 1.8),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    key: ValueKey('flashcard-share-${_recordId(card)}'),
                    onPressed: onShare,
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('اشتراک‌گذاری فلش‌کارت'),
                  ),
                  TextButton.icon(
                    key: ValueKey('flashcard-copy-${_recordId(card)}'),
                    onPressed: onCopy,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('کپی فلش‌کارت'),
                  ),
                ],
              ),
              const Text(
                'فقط پرسش و پاسخ همین کارت ارسال می‌شود؛ '
                'سوابق مرور و اطلاعات پروفایل تو ارسال نمی‌شوند.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.blueGrey,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'پس از تلاش برای یادآوری، کیفیت پاسخ را انتخاب کن:',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: canReview ? () => onReview(1) : null,
                    child: const Text('فراموش کردم'),
                  ),
                  OutlinedButton(
                    onPressed: canReview ? () => onReview(3) : null,
                    child: const Text('سخت بود'),
                  ),
                  FilledButton(
                    onPressed: canReview ? () => onReview(4) : null,
                    child: const Text('خوب بود'),
                  ),
                  FilledButton.tonal(
                    onPressed: canReview ? () => onReview(5) : null,
                    child: const Text('خیلی آسان'),
                  ),
                ],
              ),
            ] else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: canReview ? onReveal : null,
                  child: const Text('نمایش پاسخ'),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'ویرایش فلش‌کارت',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: saving ? null : onEdit,
                  ),
                  IconButton(
                    tooltip: 'حذف فلش‌کارت',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: saving ? null : onDelete,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StudyTipsPage extends StatefulWidget {
  const StudyTipsPage({super.key});

  static const MethodChannel _shareChannel = MethodChannel(
    'ir.moshaver.tahsili/share',
  );

  static String buildShareText(int index) {
    final tip = tips[index];
    return [
      tip.$1,
      tip.$2,
      'تمرین پیشنهادی: ${tip.$3}',
      'برای یادگیری بهتر، شناخت نقاط ضعف درسی و برنامه‌ریزی مؤثرتر، '
          'سیمرغ را نصب کن:',
      simorghStudyDownloadUrl,
    ].join('\n\n');
  }

  static const tips = [
    (
      'یادآوری فعال؛ مهم‌ترین تمرین حافظه',
      'پس از مطالعه یک بخش، کتاب را ببند و بدون نگاه‌کردن، '
          'نکته‌ها را با زبان خودت توضیح بده یا به چند سؤال پاسخ بده. '
          'سپس پاسخ‌ها را با منبع بررسی و اشتباه‌ها را اصلاح کن.',
      'بعد از هر بخش، سه سؤال از خودت بپرس و از حافظه جواب بده.',
    ),
    (
      'مرور فاصله‌دار',
      'به‌جای فشرده‌خوانی در شب امتحان، مطالب را در چند نوبت و با '
          'فاصله مرور کن. مطالب دشوار را زودتر و بیشتر مرور کن؛ '
          'برای مطالب آسان فاصله را بیشتر کن.',
      'یک مرور کوتاه همان روز، روز بعد و چند روز بعد انجام بده.',
    ),
    (
      'تمرین ترکیبی',
      'پس از یادگیری اولیه، سؤال‌های چند مبحث مرتبط را با هم تمرین کن. '
          'این کار کمک می‌کند تشخیص بدهی هر مسئله به چه مفهوم یا روشی '
          'نیاز دارد؛ نه اینکه فقط یک الگوی تکراری را دنبال کنی.',
      'در یک نوبت، چند سؤال از دو یا سه مبحث مرتبط حل کن.',
    ),
    (
      'یادگیری با توضیح دادن',
      'موضوع را طوری توضیح بده که انگار می‌خواهی به یک دوست آموزش بدهی. '
          'برای مفهوم‌های دشوار مثال ساده بساز و ارتباط آن‌ها را با '
          'چیزهایی که از قبل می‌دانی پیدا کن.',
      'یک مفهوم را در دو دقیقه و بدون خواندن متن توضیح بده.',
    ),
    (
      'شنیدن و تصویرسازی ذهنی',
      'برای مطالب مناسب، یک توضیح صوتی کوتاه گوش کن. هنگام شنیدن مکث کن، '
          'صحنه یا مفهوم را در ذهن مجسم کن و بعد با زبان خودت بازگو کن. '
          'صوت می‌تواند مکمل کتاب و تصویر باشد؛ برای همه درس‌ها '
          'جایگزین آن‌ها نیست.',
      'پس از یک بخش صوتی، آنچه را تصور و فهمیده‌ای در چند جمله بنویس.',
    ),
    (
      'خلاصه‌نویسی مفهومی',
      'خلاصه‌نویسی را به رونویسی تبدیل نکن. ابتدا از حافظه نکته‌ها را '
          'بنویس و سپس منبع را بررسی کن. رابطه‌ها، تفاوت‌ها و مثال‌های '
          'مهم را با کلمات خودت ثبت کن.',
      'برای هر مبحث، چند نکته کلیدی و یک مثال از حافظه بنویس.',
    ),
    (
      'بازه‌های تمرکز و استراحت',
      '۲۵ دقیقه مطالعه و ۵ دقیقه استراحت می‌تواند نقطه شروع باشد، '
          'نه قانون ثابت. بازه را با سن، دشواری درس و توان تمرکز خودت '
          'تنظیم کن و هنگام مطالعه اعلان‌ها را کنار بگذار.',
      'یک بازه کوتاه بدون تلفن همراه اجرا کن و سپس کمی حرکت کن.',
    ),
    (
      'تحلیل اشتباه‌ها و آمادگی امتحان',
      'پس از حل نمونه‌سؤال، فقط نمره را بررسی نکن. مشخص کن اشتباه از '
          'نفهمیدن مفهوم، فراموشی، پیش‌نیاز، روش حل یا بی‌دقتی بوده است. '
          'بعد از رفع علت، یک سؤال مشابه حل کن.',
      'دفترچه‌ای برای ثبت علت اشتباه‌ها و راه اصلاح آن‌ها داشته باش.',
    ),
    (
      'خواب و تعادل',
      'خواب کافی، استراحت، آب و حرکت بدنی به توجه و یادگیری کمک می‌کنند. '
          'کم‌خوابی و مطالعه فرسایشی را با ساعت مطالعه بیشتر جبران نکن.',
      'برای خواب و استراحت هم مانند درس، زمان مشخص در نظر بگیر.',
    ),
  ];

  @override
  State<StudyTipsPage> createState() => _StudyTipsPageState();
}

class _StudyTipsPageState extends State<StudyTipsPage> {
  static const _selectedKey = 'simorgh.study_guide.selected.v1';
  static const _completedKey = 'simorgh.study_guide.completed.v1';
  static const _feedbackKey = 'simorgh.study_guide.feedback.v1';

  int? _selectedIndex;
  final Set<int> _completed = {};
  final Map<int, int> _feedback = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final selected = prefs.getInt(_selectedKey);
      final completed = (prefs.getStringList(_completedKey) ?? [])
          .map(int.tryParse)
          .whereType<int>()
          .where((index) => index >= 0 && index < StudyTipsPage.tips.length);
      final feedback = <int, int>{};
      for (final item in prefs.getStringList(_feedbackKey) ?? <String>[]) {
        final parts = item.split(':');
        if (parts.length != 2) continue;
        final index = int.tryParse(parts[0]);
        final rating = int.tryParse(parts[1]);
        if (index != null &&
            rating != null &&
            index >= 0 &&
            index < StudyTipsPage.tips.length &&
            (rating == 1 || rating == 2)) {
          feedback[index] = rating;
        }
      }
      if (!mounted) return;
      setState(() {
        _selectedIndex =
            selected != null &&
                selected >= 0 &&
                selected < StudyTipsPage.tips.length
            ? selected
            : null;
        _completed
          ..clear()
          ..addAll(completed);
        _feedback
          ..clear()
          ..addAll(feedback);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_selectedKey, _selectedIndex ?? -1);
      await prefs.setStringList(
        _completedKey,
        _completed.map((index) => index.toString()).toList(),
      );
      await prefs.setStringList(
        _feedbackKey,
        _feedback.entries
            .map((entry) => '${entry.key}:${entry.value}')
            .toList(),
      );
    } catch (_) {
      // The guide remains usable even if local preference storage is unavailable.
    }
  }

  void _selectMethod(int index) {
    setState(() => _selectedIndex = index);
    _saveProgress();
  }

  void _completeExercise(int index) {
    setState(() => _completed.add(index));
    _saveProgress();
  }

  void _rateMethod(int index, int rating) {
    setState(() => _feedback[index] = rating);
    _saveProgress();
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _shareTip(int index) async {
    final text = StudyTipsPage.buildShareText(index);
    try {
      final result = await StudyTipsPage._shareChannel.invokeMethod<bool>(
        'shareText',
        <String, Object>{'text': text},
      );
      if (result == false) {
        _notify('اشتراک‌گذاری در دسترس نیست. از گزینه کپی استفاده کن.');
      }
    } on MissingPluginException {
      _notify('اشتراک‌گذاری در این نسخه در دسترس نیست. متن را کپی کن.');
    } on PlatformException {
      _notify('باز کردن پنجره اشتراک‌گذاری ممکن نشد. متن را کپی کن.');
    } catch (_) {
      _notify('اشتراک‌گذاری ممکن نشد. دوباره تلاش کن.');
    }
  }

  Future<void> _copyTip(int index) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: StudyTipsPage.buildShareText(index)),
      );
      _notify('متن مطلب و لینک نصب سیمرغ کپی شد.');
    } on Object {
      _notify('کپی انجام نشد. دوباره تلاش کن.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('روش‌های مؤثر مطالعه')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const NoticeCard(
          text:
              'این راهنمای عمومی و آفلاین است. لازم نیست همه روش‌ها را '
              'هم‌زمان اجرا کنی. از یادآوری فعال و مرور فاصله‌دار شروع کن؛ '
              'روش مناسب را با نوع درس و شرایط خودت هماهنگ کن.',
          icon: Icons.menu_book_outlined,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'مسیر تمرین من',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  _loading
                      ? 'در حال خواندن پیشرفت ذخیره‌شده...'
                      : 'از ${StudyTipsPage.tips.length} روش، '
                            '${_completed.length} تمرین را انجام داده‌ای.',
                  style: const TextStyle(height: 1.7),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: _completed.length / StudyTipsPage.tips.length,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 8),
                const Text(
                  'پیشرفت فقط روی همین دستگاه ذخیره می‌شود.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        for (var index = 0; index < StudyTipsPage.tips.length; index++)
          _buildTipCard(index),
      ],
    ),
  );

  Widget _buildTipCard(int index) {
    final tip = StudyTipsPage.tips[index];
    final selected = _selectedIndex == index;
    final completed = _completed.contains(index);
    final rating = _feedback[index];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    tip.$1,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (completed)
                  const Padding(
                    padding: EdgeInsetsDirectional.only(start: 4),
                    child: Icon(Icons.check_circle, color: teal, size: 22),
                  ),
                IconButton(
                  key: Key('study_share_$index'),
                  tooltip: 'اشتراک‌گذاری این مطلب',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shareTip(index),
                  icon: const Icon(Icons.share_outlined),
                ),
                IconButton(
                  key: Key('study_copy_$index'),
                  tooltip: 'کپی مطلب و لینک نصب',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _copyTip(index),
                  icon: const Icon(Icons.copy_outlined),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(tip.$2, style: const TextStyle(height: 1.8)),
            const SizedBox(height: 10),
            Text(
              'تمرین پیشنهادی: ${tip.$3}',
              style: const TextStyle(color: teal, height: 1.7),
            ),
            const SizedBox(height: 12),
            if (!selected)
              OutlinedButton.icon(
                key: Key('study_select_$index'),
                onPressed: () => _selectMethod(index),
                icon: const Icon(Icons.play_arrow),
                label: const Text('انتخاب و شروع تمرین'),
              ),
            if (selected) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: teal.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تمرین کوتاه تو',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(tip.$3, style: const TextStyle(height: 1.7)),
                    const SizedBox(height: 10),
                    if (completed)
                      const Row(
                        children: [
                          Icon(Icons.check_circle, color: teal, size: 19),
                          SizedBox(width: 6),
                          Text('این تمرین را انجام داده‌ای.'),
                        ],
                      )
                    else
                      FilledButton.icon(
                        key: Key('study_complete_$index'),
                        onPressed: () => _completeExercise(index),
                        icon: const Icon(Icons.check),
                        label: const Text('تمرین را انجام دادم'),
                      ),
                    const Divider(height: 24),
                    const Text(
                      'این روش برایت چقدر مفید بود؟',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          key: Key('study_feedback_helpful_$index'),
                          label: const Text('مفید بود'),
                          selected: rating == 1,
                          onSelected: (_) => _rateMethod(index, 1),
                        ),
                        ChoiceChip(
                          key: Key('study_feedback_unsure_$index'),
                          label: const Text('هنوز مطمئن نیستم'),
                          selected: rating == 2,
                          onSelected: (_) => _rateMethod(index, 2),
                        ),
                      ],
                    ),
                    if (rating != null)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'بازخوردت روی همین دستگاه ذخیره شد.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({this.initialTask});

  final Map<String, dynamic>? initialTask;

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController title;
  late final TextEditingController subject;
  late final TextEditingController duration;
  late DateTime dueDate;

  @override
  void initState() {
    super.initState();
    final task = widget.initialTask;
    title = TextEditingController(text: task?['title']?.toString() ?? '');
    subject = TextEditingController(text: task?['subject']?.toString() ?? '');
    duration = TextEditingController(text: faNumber(task?['minutes'] ?? 30));
    dueDate = _parseDate(task?['dueDate']) ?? DateTime.now();
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final firstDate = dueDate.isBefore(DateTime(now.year - 5))
        ? DateTime(dueDate.year)
        : DateTime(now.year - 5);
    final lastDate = dueDate.isAfter(DateTime(now.year + 5))
        ? DateTime(dueDate.year, 12, 31)
        : DateTime(now.year + 5, 12, 31);
    final picked = await showJalaliDatePicker(
      context,
      initialDate: dueDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'موعد انجام برنامه',
    );
    if (picked != null && mounted) {
      setState(() => dueDate = picked);
    }
  }

  @override
  void dispose() {
    title.dispose();
    subject.dispose();
    duration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('یک قدم تازه برای مطالعه'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('task_title_field'),
                controller: title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'چه کاری می‌خواهی انجام بدهی؟',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'عنوان کار را بنویس.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: subject,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'درس (اختیاری)'),
              ),
              TextFormField(
                key: const Key('task_duration_field'),
                controller: duration,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'زمان مطالعه به دقیقه',
                ),
                validator: (value) {
                  final number = int.tryParse(
                    digitsToEnglish(value ?? '').trim(),
                  );

                  return number == null ||
                          number < 1 ||
                          number > _maxTaskMinutes
                      ? 'زمان باید بین ۱ تا ۱۴۴۰ دقیقه باشد.'
                      : null;
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: const Text('موعد انجام'),
                subtitle: Text(_formatDate(isoDay(dueDate))),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: pickDate,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        key: const Key('add_task_submit'),
        onPressed: () {
          if (form.currentState?.validate() == true) {
            Navigator.pop(context, {
              'title': title.text.trim(),
              'subject': subject.text.trim(),
              'minutes': digitsToEnglish(duration.text.trim()),
              'dueDate': isoDay(dueDate),
            });
          }
        },
        child: Text(widget.initialTask == null ? 'افزودن' : 'ذخیره تغییرات'),
      ),
    ],
  );
}

class _ExamDialog extends StatefulWidget {
  const _ExamDialog();

  @override
  State<_ExamDialog> createState() => _ExamDialogState();
}

class _ExamDialogState extends State<_ExamDialog> {
  final form = GlobalKey<FormState>();
  final subject = TextEditingController();
  final score = TextEditingController();
  final max = TextEditingController(text: '۲۰');

  @override
  void dispose() {
    subject.dispose();
    score.dispose();
    max.dispose();
    super.dispose();
  }

  double? _number(String value) =>
      double.tryParse(digitsToEnglish(value).trim());

  String? _validateScore(String? value) {
    final earned = _number(value ?? '');
    final total = _number(max.text);

    if (earned == null ||
        !earned.isFinite ||
        total == null ||
        !total.isFinite ||
        total <= 0 ||
        total > 1000 ||
        earned < 0 ||
        earned > total) {
      return 'نمره باید بین صفر و نمره کل باشد.';
    }

    return null;
  }

  String? _validateMax(String? value) {
    final total = _number(value ?? '');
    final earned = _number(score.text);

    if (total == null || !total.isFinite || total <= 0 || total > 1000) {
      return 'نمره کل باید بیشتر از صفر و حداکثر ۱۰۰۰ باشد.';
    }

    if (earned != null) {
      if (!earned.isFinite || earned < 0) {
        return 'نمره کسب‌شده باید عددی معتبر و نامنفی باشد.';
      }

      if (earned > total) {
        return 'نمره کسب‌شده نباید از نمره کل بیشتر باشد.';
      }
    }

    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ثبت نتیجه آزمون'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('exam_subject_field'),
                controller: subject,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'نام درس'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'نام درس را بنویس.'
                    : null,
              ),
              TextFormField(
                key: const Key('exam_score_field'),
                controller: score,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'نمره کسب‌شده'),
                validator: _validateScore,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: max,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'نمره کل'),
                validator: _validateMax,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState?.validate() == true) {
            Navigator.pop(context, {
              'subject': subject.text.trim(),
              'score': digitsToEnglish(score.text.trim()),
              'max': digitsToEnglish(max.text.trim()),
            });
          }
        },
        child: const Text('ثبت نمره'),
      ),
    ],
  );
}

class _CardDialog extends StatefulWidget {
  const _CardDialog({this.card});
  final Map<String, dynamic>? card;

  @override
  State<_CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends State<_CardDialog> {
  final form = GlobalKey<FormState>();
  late final q = TextEditingController(
    text: widget.card?['q']?.toString() ?? '',
  );
  late final a = TextEditingController(
    text: widget.card?['a']?.toString() ?? '',
  );
  late final topic = TextEditingController(
    text: widget.card?['topic']?.toString() ?? '',
  );
  late final subject = TextEditingController(
    text: widget.card?['subject']?.toString() ?? '',
  );

  @override
  void dispose() {
    q.dispose();
    a.dispose();
    topic.dispose();
    subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.card == null ? 'فلش‌کارت جدید' : 'ویرایش فلش‌کارت'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: q,
                maxLines: 2,
                maxLength: 1000,
                decoration: const InputDecoration(labelText: 'پرسش'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'پرسش را بنویس.'
                    : null,
              ),
              TextFormField(
                controller: a,
                maxLines: 3,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'پاسخ'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'پاسخ را بنویس.'
                    : null,
              ),
              TextFormField(
                controller: subject,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'نام درس',
                  hintText: 'مثلاً ریاضی یا زیست‌شناسی',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'نام درس را بنویس.'
                    : null,
              ),
              TextFormField(
                controller: topic,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'مبحث یا فصل (اختیاری؛ برای گزارش یادگیری)',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState?.validate() == true) {
            Navigator.pop(context, {
              'q': q.text.trim(),
              'a': a.text.trim(),
              'topic': topic.text.trim(),
              'subject': subject.text.trim(),
            });
          }
        },
        child: const Text('ذخیره'),
      ),
    ],
  );
}
