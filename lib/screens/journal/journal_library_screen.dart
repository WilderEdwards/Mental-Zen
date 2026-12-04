import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 07: Journal library ("Your journal").
/// Supports filtering entries by tag and resuming device-local drafts.
class JournalLibraryScreen extends ConsumerStatefulWidget {
  const JournalLibraryScreen({super.key});

  @override
  ConsumerState<JournalLibraryScreen> createState() =>
      _JournalLibraryScreenState();
}

class _JournalLibraryScreenState extends ConsumerState<JournalLibraryScreen> {
  String _selectedTag = 'All';

  @override
  Widget build(BuildContext context) {
    final journalState = ref.watch(journalProvider);
    final allEntries = journalState.activeEntries;
    final availableTags = <String>{
      'All',
      for (final e in allEntries) ...e.tags,
    }.toList();

    final entries = _selectedTag == 'All'
        ? allEntries
        : allEntries.where((e) => e.tags.contains(_selectedTag)).toList();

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
                  'Your private journal entries. Tap "+ New entry" to write, filter by tag, or tap any saved entry to read or edit it.',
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
                  if (availableTags.length > 1) ...[
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: availableTags.map((tag) {
                          final selected = _selectedTag == tag;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(tag),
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
                              onSelected: (_) =>
                                  setState(() => _selectedTag = tag),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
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
                          'No journal entries match "$_selectedTag".',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: AppColors.mutedInk),
                        ),
                      ),
                    )
                  else
                    ...entries.map((entry) {
                      final dateStr =
                          DateFormat('MMM d').format(entry.updatedAt);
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
