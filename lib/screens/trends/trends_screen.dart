import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:mental_zen/screens/trends/widgets/apple_mood_chart.dart';

/// Wireframe 06: Mood trends ("Mood timeline").
/// Features the Apple Sleep–style mood chart with gaps on missing days,
/// open typography without boxed borders, and the Featured AI Reflection prompt.
class TrendsScreen extends ConsumerStatefulWidget {
  const TrendsScreen({super.key});

  @override
  ConsumerState<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends ConsumerState<TrendsScreen> {
  bool _is14Days = true;
  int? _selectedDayIndex;
  bool _showDebugInfo = false;

  @override
  Widget build(BuildContext context) {
    final moods = ref.watch(moodsProvider);
    final promptAsync = ref.watch(reflectionPromptProvider);

    final daysCount = _is14Days ? 14 : 7;
    final now = DateTime.now();
    final days = List.generate(
      daysCount,
      (i) => now.subtract(Duration(days: daysCount - 1 - i)),
    );

    final rangeLabel =
        '${DateFormat('MMM d').format(days.first)} – ${DateFormat('MMM d').format(days.last)}';

    final loggedEntries = <MoodEntry>[];
    for (final d in days) {
      final entry = moods[MoodEntry.formatLocalDate(d)];
      if (entry != null) loggedEntries.add(entry);
    }

    final loggedCount = loggedEntries.length;
    final missingCount = daysCount - loggedCount;
    final hasEnoughForTrend = loggedCount >= (_is14Days ? 5 : 3);
    final avgRating = loggedEntries.isEmpty
        ? null
        : (loggedEntries.map((e) => e.rating).reduce((a, b) => a + b) /
                loggedEntries.length)
            .round();

    MoodEntry? selectedEntry;
    String? selectedLabel;
    if (_selectedDayIndex != null &&
        _selectedDayIndex! >= 0 &&
        _selectedDayIndex! < days.length) {
      final d = days[_selectedDayIndex!];
      selectedEntry = moods[MoodEntry.formatLocalDate(d)];
      selectedLabel = DateFormat('EEE, MMM d').format(d);
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
        children: [
          const PageHeader(
            title: 'Mood timeline',
            helpTitle: 'Mood Trends',
            helpText:
                'See your mood check-ins over 7 or 14 days. Blank spaces mean no check-in was logged that day. Limited entries make trends uncertain, and this chart does not diagnose.',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              children: [
                // Range & 7D/14D switcher (no outer box)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      rangeLabel,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.secondary,
                          ),
                    ),
                    Row(
                      children: [
                        _RangeChip(
                          label: '7D',
                          selected: !_is14Days,
                          onTap: () => setState(() {
                            _is14Days = false;
                            _selectedDayIndex = null;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _RangeChip(
                          label: '14D',
                          selected: _is14Days,
                          onTap: () => setState(() {
                            _is14Days = true;
                            _selectedDayIndex = null;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Apple Sleep–style chart directly on white canvas
                if (loggedCount == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        'No check-ins in this range yet.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  )
                else
                  AppleMoodChart(
                    days: days,
                    moods: moods,
                    selectedDayIndex: _selectedDayIndex,
                    onSelectDay: (idx) =>
                        setState(() => _selectedDayIndex = idx),
                  ),

                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 14),

                // Open summary text (no box)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$loggedCount / $daysCount logged · $missingCount missing',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (avgRating != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.tertiary.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${MoodEntry.labelFor(avgRating)} ($avgRating/5)',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  !hasEnoughForTrend
                      ? 'Log at least ${_is14Days ? 5 : 3} days for a clearer trend.'
                      : selectedLabel != null
                          ? (selectedEntry != null
                              ? '$selectedLabel: ${selectedEntry.rating}/5 (${MoodEntry.labelFor(selectedEntry.rating)})'
                              : '$selectedLabel: No check-in logged')
                          : 'Tap any day block above to inspect that day.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: selectedEntry != null
                            ? AppColors.secondary
                            : AppColors.mutedInk,
                      ),
                ),

                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 16),

                // Featured AI Logic: Open Reflection Prompt section (no box)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Reflection prompt',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: () =>
                              ref.invalidate(reflectionPromptProvider),
                          tooltip: 'New reflection prompt',
                          icon: const FeatherIcon(
                            'refresh-cw',
                            size: 16,
                            color: AppColors.secondary,
                          ),
                        ),
                        promptAsync.maybeWhen(
                          data: (res) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: res.isGenerated
                                  ? AppColors.tertiary.withValues(alpha: 0.6)
                                  : AppColors.border.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              res.isGenerated ? 'AI' : 'Fixed',
                              style: const TextStyle(
                                fontFamily: AppTheme.serifFont,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          orElse: () => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                promptAsync.when(
                  data: (res) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        res.prompt,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: AppColors.primary,
                            ),
                      ),
                      if (res.fallbackReason != null ||
                          res.sentPayloadPreview != null) ...[
                        const SizedBox(height: 10),
                        InkWell(
                          onTap: () => setState(
                            () => _showDebugInfo = !_showDebugInfo,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Debug Info',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: AppColors.secondary),
                                ),
                                const SizedBox(width: 4),
                                FeatherIcon(
                                  _showDebugInfo
                                      ? 'chevron-up'
                                      : 'chevron-down',
                                  size: 14,
                                  color: AppColors.secondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showDebugInfo) ...[
                          if (res.fallbackReason != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              res.fallbackReason!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          if (res.sentPayloadPreview != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Sent: ${res.sentPayloadPreview} (no journal text or PII)',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ],
                    ],
                  ),
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const Text(
                    ReflectionPromptResult.fixedBaselinePrompt,
                  ),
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

class _RangeChip extends StatelessWidget {
  const _RangeChip({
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
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTheme.serifFont,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.background : AppColors.primary,
          ),
        ),
      ),
    );
  }
}
