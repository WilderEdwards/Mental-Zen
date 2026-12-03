import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 11: Journal editor ("Private entry").
/// Clean borderless writing surface with a larger serif title and Save/Delete
/// pinned to the bottom.
class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({super.key, this.entryId});

  final String? entryId;

  @override
  ConsumerState<JournalEditorScreen> createState() =>
      _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late final TextEditingController _tagController;
  late List<String> _tags;
  int? _initialRevision;
  bool _draftSavedBanner = false;

  @override
  void initState() {
    super.initState();
    final jState = ref.read(journalProvider);
    JournalEntry? existing;
    if (widget.entryId != null) {
      for (final e in jState.entries) {
        if (e.id == widget.entryId && !e.isDeleted) {
          existing = e;
          break;
        }
      }
    }

    final useDraft =
        jState.hasUnsavedDraft && jState.draftEntryId == widget.entryId;

    _titleController = TextEditingController(
      text: useDraft ? jState.draftTitle : (existing?.title ?? ''),
    );
    _bodyController = TextEditingController(
      text: useDraft ? jState.draftBody : (existing?.body ?? ''),
    );
    _tagController = TextEditingController();
    _tags = List<String>.from(
      useDraft ? jState.draftTags : (existing?.tags ?? const []),
    );
    _initialRevision = existing?.revision;
    _draftSavedBanner = useDraft;

    _titleController.addListener(_autosaveDraft);
    _bodyController.addListener(_autosaveDraft);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _autosaveDraft() {
    ref.read(journalProvider.notifier).saveDraftLocally(
          title: _titleController.text,
          body: _bodyController.text,
          tags: _tags,
          entryId: widget.entryId,
        );
    if (!_draftSavedBanner && mounted) {
      setState(() => _draftSavedBanner = true);
    }
  }

  void _addTag() {
    final t = _tagController.text.trim();
    if (t.isEmpty || _tags.length >= JournalEntry.maxTags) return;
    if (!_tags.contains(t)) {
      setState(() => _tags.add(t));
      _autosaveDraft();
    }
    _tagController.clear();
  }

  Future<void> _save({bool forceOverwrite = false}) async {
    try {
      await ref.read(journalProvider.notifier).saveEntry(
            id: widget.entryId,
            title: _titleController.text,
            body: _bodyController.text,
            tags: _tags,
            expectedRevision: _initialRevision,
            forceOverwrite: forceOverwrite,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Entry saved.')),
      );
      context.pop();
    } on JournalRevisionConflictException catch (conflict) {
      if (!mounted) return;
      _showConflictDialog(conflict.latestEntry);
    } on JournalValidationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showConflictDialog(JournalEntry latest) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.background,
        title: Text(
          'Entry changed elsewhere',
          style: Theme.of(ctx).textTheme.titleLarge,
        ),
        content: Text(
          'A newer version (rev ${latest.revision}) exists. You can load the latest version or save yours as a separate copy.',
          style: Theme.of(ctx).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _titleController.text = latest.title;
                _bodyController.text = latest.body;
                _tags = List<String>.from(latest.tags);
                _initialRevision = latest.revision;
              });
            },
            child: const Text('Load latest'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(journalProvider.notifier).saveEntry(
                    id: null,
                    title: '${_titleController.text.trim()} (copy)',
                    body: _bodyController.text,
                    tags: _tags,
                  );
              if (mounted) context.pop();
            },
            child: const Text('Save a copy'),
          ),
        ],
      ),
    );
  }

  void _delete() {
    if (widget.entryId == null) {
      ref.read(journalProvider.notifier).clearDraft();
      context.pop();
      return;
    }
    final notifier = ref.read(journalProvider.notifier);
    notifier.deleteEntry(widget.entryId!);
    context.pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Entry deleted.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: notifier.undoDelete,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: 'Private entry',
              helpTitle: 'Journal Editor',
              helpText:
                  'Write freely here. Your draft stays saved on your device even if you leave halfway through. You can add up to 5 tags, save, or delete with Undo.',
              onBack: () => context.pop(),
              trailing: widget.entryId != null
                  ? PopupMenuButton<String>(
                      icon: const FeatherIcon('more-vertical', size: 18),
                      onSelected: (val) {
                        if (val == 'conflict') {
                          ref
                              .read(journalProvider.notifier)
                              .simulateRemoteConflict(widget.entryId!);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Simulated remote edit. Tap Save entry to test conflict.',
                              ),
                            ),
                          );
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'conflict',
                          child: Text('Simulate revision conflict'),
                        ),
                      ],
                    )
                  : null,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Larger borderless title field
                    TextField(
                      controller: _titleController,
                      style: Theme.of(context).textTheme.headlineMedium,
                      decoration: const InputDecoration(
                        hintText: 'Title (optional)',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    // Borderless writing area
                    TextField(
                      controller: _bodyController,
                      maxLines: null,
                      minLines: 8,
                      maxLength: JournalEntry.maxBodyLength,
                      style: Theme.of(context).textTheme.bodyLarge,
                      decoration: const InputDecoration(
                        hintText: 'What felt important today? Write here...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tagController,
                            decoration: InputDecoration(
                              hintText:
                                  'Add tag (${_tags.length}/${JournalEntry.maxTags})',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 8),
                            ),
                            onSubmitted: (_) => _addTag(),
                          ),
                        ),
                        IconButton(
                          onPressed: _addTag,
                          icon: const FeatherIcon(
                            'plus',
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                    if (_tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _tags
                            .map(
                              (t) => Chip(
                                label: Text(t),
                                backgroundColor:
                                    AppColors.tertiary.withValues(alpha: 0.35),
                                side: BorderSide.none,
                                onDeleted: () {
                                  setState(() => _tags.remove(t));
                                  _autosaveDraft();
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const FeatherIcon(
                          'shield',
                          size: 14,
                          color: AppColors.mutedInk,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _draftSavedBanner
                              ? 'Draft saved here on your device'
                              : 'Private to your account',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Pinned bottom actions: Save entry & Delete entry
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton(
                    onPressed: () => _save(),
                    child: const Text('Save entry'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _delete,
                    child: const Text(
                      'Delete entry',
                      style: TextStyle(color: AppColors.secondary),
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
