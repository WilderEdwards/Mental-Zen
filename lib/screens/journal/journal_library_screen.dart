import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 07: Journal library ("Your journal").
class JournalLibraryScreen extends ConsumerWidget {
  const JournalLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final journalState = ref.watch(journalProvider);
    final entries = journalState.activeEntries;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
        children: [
          const PageHeader(
            title: 'Your journal',
            helpTitle: 'Journal Library',
            helpText:
                'Your private journal entries. Tap "+ New entry" to write, or tap any saved entry to read or edit it. Drafts are saved on your device automatically.',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                ElevatedButton.icon(
                  onPressed: () => context.push('/journal/editor'),
                  icon: const FeatherIcon(
                    'plus',
                    size: 18,
                    color: AppColors.background,
                  ),
                  label: const Text('New entry'),
                ),
                if (journalState.hasUnsavedDraft) ...[
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => context.push(
                      journalState.draftEntryId != null
                          ? '/journal/editor?id=${journalState.draftEntryId}'
                          : '/journal/editor',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          const FeatherIcon(
                            'file-text',
                            size: 18,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Unsaved draft on device · Tap to resume',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: AppColors.secondary),
                            ),
                          ),
                          const FeatherIcon(
                            'chevron-right',
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        'No journal entries yet.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: AppColors.mutedInk),
                      ),
                    ),
                  )
                else
                  ...entries.map((entry) {
                    final dateStr = DateFormat('MMM d').format(entry.updatedAt);
                    return Column(
                      children: [
                        InkWell(
                          onTap: () =>
                              context.push('/journal/editor?id=${entry.id}'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$dateStr · ${entry.title}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        entry.body,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Open',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(color: AppColors.secondary),
                                ),
                                const SizedBox(width: 4),
                                const FeatherIcon(
                                  'chevron-right',
                                  size: 16,
                                  color: AppColors.secondary,
                                ),
                              ],
                            ),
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
}
