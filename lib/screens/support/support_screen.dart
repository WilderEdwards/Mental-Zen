import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 05: Support ("Find support").
class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final support = ref.watch(supportProvider);
    final items = support.filteredResources;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
        children: [
          const PageHeader(
            title: 'Find support',
            helpTitle: 'Support Resources',
            helpText:
                'Browse non-clinical grounding exercises and campus or crisis resources. Save favorites to find them quickly later.',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Row(
                  children: ['All', 'Grounding', 'Saved'].map((filter) {
                    final selected = support.activeFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: selected,
                        checkmarkColor: AppColors.background,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.background,
                        labelStyle: TextStyle(
                          fontFamily: AppTheme.serifFont,
                          fontSize: 13,
                          color: selected
                              ? AppColors.background
                              : AppColors.primary,
                        ),
                        side: BorderSide(
                          color: selected
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                        onSelected: (_) => ref
                            .read(supportProvider.notifier)
                            .setFilter(filter),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                ...items.map((res) {
                  final isSaved = support.savedIds.contains(res.id);
                  return Column(
                    children: [
                      InkWell(
                        onTap: () => context.push('/support/${res.id}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      res.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            color: res.isUrgent
                                                ? AppColors.secondary
                                                : AppColors.primary,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${res.sourceName} · Reviewed ${res.reviewDate}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => ref
                                    .read(supportProvider.notifier)
                                    .toggleSaved(res.id),
                                icon: FeatherIcon(
                                  'bookmark',
                                  size: 18,
                                  color: isSaved
                                      ? AppColors.secondary
                                      : AppColors.mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                  );
                }),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => context.push('/support/res-urgent'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Get urgent help ->',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: AppColors.secondary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Local support resources. This app is not monitored and does not provide clinical care.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const FeatherIcon(
                          'phone-call',
                          size: 18,
                          color: AppColors.secondary,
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
    );
  }
}
