import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:mental_zen/services/reflection_ai_service.dart';

/// Wireframe 04: Home / Today.
/// Shows time-of-day personalized greeting, two horizontal rounded pill buttons
/// for logging mood & writing in journal, and a trend stat with icon.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  String _greetingForHour(int hour, String name) {
    final period = hour < 12
        ? 'Good morning'
        : (hour < 17 ? 'Good afternoon' : 'Good evening');
    final cleanName = name.trim();
    return cleanName.isEmpty ? '$period.' : '$period, $cleanName';
  }

  ({String label, String icon, Color color}) _trendSummary(
    List<MoodEntry> last7,
  ) {
    if (last7.length < 3) {
      return (
        label: 'Trend: Log ${3 - last7.length} more days',
        icon: 'minus',
        color: AppColors.mutedInk,
      );
    }
    final pattern = ReflectionAiService.computeCoarsePattern(
      last7.map((e) => e.rating).toList(),
    );
    switch (pattern) {
      case CoarseMoodPattern.steadyHigh:
      case CoarseMoodPattern.rising:
        return (
          label: 'Trend: Good week',
          icon: 'trending-up',
          color: AppColors.secondary,
        );
      case CoarseMoodPattern.falling:
      case CoarseMoodPattern.steadyLow:
        return (
          label: 'Trend: Heavy week',
          icon: 'trending-down',
          color: AppColors.primary,
        );
      case CoarseMoodPattern.mixed:
        return (
          label: 'Trend: Mixed week',
          icon: 'activity',
          color: AppColors.secondary,
        );
      case CoarseMoodPattern.balanced:
      case CoarseMoodPattern.insufficientData:
        return (
          label: 'Trend: Steady week',
          icon: 'minus',
          color: AppColors.secondary,
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final moods = ref.watch(moodsProvider);
    final moodsNotifier = ref.read(moodsProvider.notifier);
    final now = DateTime.now();
    final todayKey = MoodEntry.formatLocalDate(now);
    final todayMood = moods[todayKey];
    final last7 = moodsNotifier.last7Days();
    final trend = _trendSummary(last7);
    final formattedDate = DateFormat('EEEE, MMM d').format(now);
    final greeting = _greetingForHour(now.hour, user?.name ?? 'Adi');

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/home_bg.jpg',
            fit: BoxFit.cover,
          ),
          // Soft light veil so plum (#512D38) text stays crisp and readable
          ColoredBox(
            color: AppColors.background.withValues(alpha: 0.25),
          ),
          SafeArea(
            bottom: false,
            child: Column(
            children: [
              PageHeader(
                title: 'Today',
                helpTitle: 'Today',
                helpText:
                    'Your daily home screen. Check in with your mood, start a journal entry, or open Trends and Profile.',
                trailing: IconButton(
                  onPressed: () => context.push('/settings'),
                  tooltip: 'Profile',
                  icon: const FeatherIcon('user', size: 20),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    // Personalized greeting + today's check-in badge
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                greeting,
                                style:
                                    Theme.of(context).textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                todayMood == null
                                    ? '$formattedDate · Daily check-in'
                                    : '$formattedDate · ${todayMood.rating}/5 (${MoodEntry.labelFor(todayMood.rating)})',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: todayMood != null
                                ? AppColors.primary
                                : AppColors.background.withValues(alpha: 0.75),
                          ),
                          child: Center(
                            child: todayMood != null
                                ? Text(
                                    '${todayMood.rating}',
                                    style: const TextStyle(
                                      fontFamily: AppTheme.headingFont,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 18,
                                      color: AppColors.background,
                                    ),
                                  )
                                : const FeatherIcon(
                                    'sun',
                                    size: 20,
                                    color: AppColors.primary,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Two horizontal rounded rectangular pill buttons
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => context.push('/mood-check-in'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.background,
                              minimumSize: const Size(0, 54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(32),
                              ),
                            ),
                            icon: const FeatherIcon(
                              'smile',
                              size: 18,
                              color: AppColors.tertiary,
                            ),
                            label: Text(
                              todayMood == null ? 'Log mood' : 'Edit mood',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => context.push('/journal/editor'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  AppColors.background.withValues(alpha: 0.82),
                              foregroundColor: AppColors.primary,
                              elevation: 0,
                              minimumSize: const Size(0, 54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(32),
                              ),
                            ),
                            icon: const FeatherIcon(
                              'edit-3',
                              size: 18,
                              color: AppColors.primary,
                            ),
                            label: const Text('Journal'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Divider(
                      color: AppColors.primary.withValues(alpha: 0.16),
                    ),
                    const SizedBox(height: 12),

                    // Trend stat row with accompanying icon -> Open Trends
                    InkWell(
                      onTap: () => context.go('/trends'),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color:
                                    AppColors.background.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(
                                child: FeatherIcon(
                                  trend.icon,
                                  size: 20,
                                  color: trend.color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    trend.label,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${last7.length} of ${user?.weeklyGoal ?? 5} weekly goal · Open Trends',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.primary),
                                  ),
                                ],
                              ),
                            ),
                            const FeatherIcon(
                              'chevron-right',
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ),
        ],
      ),
    );
  }
}
