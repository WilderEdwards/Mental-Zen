import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:mental_zen/services/reminder_planner.dart';

/// Wireframe 12 & 13: Reminders — Month & Reminders — Week.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  bool _isMonthView = true;
  DateTime _selectedDate = DateTime.now();

  void _openAddReminderSheet() {
    var selectedType = 'mood';
    var selectedTime = const TimeOfDay(hour: 19, minute: 0);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'New reminder',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'mood', label: Text('Mood check-in')),
                    ButtonSegment(value: 'journal', label: Text('Journal')),
                  ],
                  selected: {selectedType},
                  onSelectionChanged: (s) =>
                      setSheetState(() => selectedType = s.first),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: selectedTime,
                    );
                    if (picked != null) {
                      setSheetState(() => selectedTime = picked);
                    }
                  },
                  icon: const FeatherIcon('clock', size: 16),
                  label: Text('Time: ${selectedTime.format(ctx)}'),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () {
                    ref.read(remindersProvider.notifier).addReminder(
                          title: selectedType == 'mood'
                              ? 'Mood check-in'
                              : 'Journal reminder',
                          localDate: MoodEntry.formatLocalDate(_selectedDate),
                          hour: selectedTime.hour,
                          minute: selectedTime.minute,
                          type: selectedType,
                        );
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Save reminder'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remState = ref.watch(remindersProvider);
    final user = ref.watch(authProvider).user;
    final remote = ref.watch(remoteConfigProvider);
    final quietStart = user?.quietHoursStart ?? 22;
    final quietEnd = user?.quietHoursEnd ?? 7;
    final dailyCap = remote.dailyReminderCap;

    final selectedKey = MoodEntry.formatLocalDate(_selectedDate);
    final dayLabel = DateFormat('EEE, MMM d').format(_selectedDate);

    final visibleItems = remState.items
        .where((r) => r.repeatDaily || r.localDate == selectedKey)
        .toList();

    // Same rules the scheduler uses, so on-screen labels match delivery.
    final suppression = {
      for (final p in ReminderPlanner.plan(
        items: visibleItems,
        remindersEnabled: user?.remindersEnabled ?? true,
        quietStart: quietStart,
        quietEnd: quietEnd,
        dailyCap: dailyCap,
      ))
        p.item.id: p.suppressedBy,
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
        children: [
          const PageHeader(
            title: 'Reminders',
            helpTitle: 'Reminders',
            helpText:
                'Switch between Month and Week views, tap a day, and manage your check-in reminders. Quiet hours and a daily cap prevent notification overload.',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                if (!remState.notificationPermissionGranted) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.secondary),
                    ),
                    child: Row(
                      children: [
                        const FeatherIcon(
                          'bell-off',
                          size: 18,
                          color: AppColors.secondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Notifications are off. Your reminders stay saved — turn them on in Android Settings or Preferences.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ToggleTab(
                          label: 'Month',
                          selected: _isMonthView,
                          onTap: () => setState(() => _isMonthView = true),
                        ),
                      ),
                      Expanded(
                        child: _ToggleTab(
                          label: 'Week',
                          selected: !_isMonthView,
                          onTap: () => setState(() => _isMonthView = false),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: _isMonthView
                      ? _buildMonthGrid(context)
                      : _buildWeekStrip(context),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      dayLabel,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    OutlinedButton.icon(
                      onPressed: _openAddReminderSheet,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(90, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const FeatherIcon('plus', size: 15),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...visibleItems.map((item) {
                  final suppressedReason = switch (suppression[item.id]) {
                    SuppressionReason.quietHours =>
                      'Suppressed: quiet hours ($quietStart:00–$quietEnd:00)',
                    SuppressionReason.dailyCap =>
                      'Suppressed: daily cap ($dailyCap/day)',
                    SuppressionReason.remindersOff =>
                      'Suppressed: reminders are off in preferences',
                    null => null,
                  };

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.title} · ${item.formattedTime}',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  if (suppressedReason != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      suppressedReason,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: AppColors.secondary),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Switch(
                              value: item.enabled,
                              activeThumbColor: AppColors.secondary,
                              onChanged: (_) => ref
                                  .read(remindersProvider.notifier)
                                  .toggleReminder(item.id),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                  );
                }),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildMonthGrid(BuildContext context) {
    final firstOfMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    final daysInMonth =
        DateTime(_selectedDate.year, _selectedDate.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday % 7;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const FeatherIcon('chevron-left', size: 18),
              onPressed: () => setState(() {
                _selectedDate = DateTime(
                  _selectedDate.year,
                  _selectedDate.month - 1,
                  1,
                );
              }),
            ),
            Text(
              DateFormat('MMMM yyyy').format(_selectedDate),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            IconButton(
              icon: const FeatherIcon('chevron-right', size: 18),
              onPressed: () => setState(() {
                _selectedDate = DateTime(
                  _selectedDate.year,
                  _selectedDate.month + 1,
                  1,
                );
              }),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: const ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa']
              .map(
                (d) => SizedBox(
                  width: 34,
                  child: Center(
                    child: Text(
                      d,
                      style: TextStyle(
                        fontFamily: AppTheme.serifFont,
                        fontSize: 12,
                        color: AppColors.mutedInk,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: leadingBlanks + daysInMonth,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemBuilder: (_, idx) {
            if (idx < leadingBlanks) return const SizedBox.shrink();
            final day = idx - leadingBlanks + 1;
            final date = DateTime(_selectedDate.year, _selectedDate.month, day);
            final isSelected = day == _selectedDate.day;
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _selectedDate = date),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? AppColors.primary : Colors.transparent,
                ),
                child: Center(
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontFamily: AppTheme.serifFont,
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w400,
                      color: isSelected
                          ? AppColors.background
                          : AppColors.primary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildWeekStrip(BuildContext context) {
    final startOfWeek = _selectedDate.subtract(
      Duration(days: _selectedDate.weekday % 7),
    );
    final weekDays = List.generate(
      7,
      (i) => startOfWeek.add(Duration(days: i)),
    );
    final rangeStr =
        '${DateFormat('MMM d').format(weekDays.first)}–${DateFormat('d, yyyy').format(weekDays.last)}';

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const FeatherIcon('chevron-left', size: 18),
              onPressed: () => setState(() {
                _selectedDate = _selectedDate.subtract(const Duration(days: 7));
              }),
            ),
            Text(rangeStr, style: Theme.of(context).textTheme.titleMedium),
            IconButton(
              icon: const FeatherIcon('chevron-right', size: 18),
              onPressed: () => setState(() {
                _selectedDate = _selectedDate.add(const Duration(days: 7));
              }),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: weekDays.map((d) {
            final isSelected = d.year == _selectedDate.year &&
                d.month == _selectedDate.month &&
                d.day == _selectedDate.day;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _selectedDate = d),
              child: Container(
                width: 40,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      DateFormat('E').format(d).substring(0, 2),
                      style: TextStyle(
                        fontFamily: AppTheme.serifFont,
                        fontSize: 11.5,
                        color: isSelected
                            ? AppColors.background
                            : AppColors.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${d.day}',
                      style: TextStyle(
                        fontFamily: AppTheme.serifFont,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? AppColors.background
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _ToggleTab extends StatelessWidget {
  const _ToggleTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTheme.serifFont,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.background : AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}
