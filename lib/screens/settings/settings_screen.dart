import 'dart:io';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 10: Profile & Preferences ("Your preferences").
/// Includes name entry for personalized greetings, clean headings without junk
/// description sentences, and no redundant "Back to Today" bottom button.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _nameController;

  // null when nothing is uploading, 0..1 while it is
  double? _uploadProgress;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: ref.read(authProvider).user?.name ?? 'Adi',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // pick a photo and upload it to users/{uid}/avatar.jpg
  Future<void> _pickAvatar() async {
    final user = ref.read(authProvider).user;
    if (user == null) return;
    if (!FirebaseBootstrap.isFirebaseReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photos need Firebase. Running in mock mode.')),
      );
      return;
    }

    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      imageQuality: 80,
    );
    if (picked == null) return; // they backed out

    final storageRef =
        FirebaseStorage.instance.ref('users/${user.uid}/avatar.jpg');
    setState(() => _uploadProgress = 0);
    try {
      final task = storageRef.putFile(
        File(picked.path),
        SettableMetadata(contentType: 'image/jpeg'),
      );

      // update the progress bar as bytes go up
      task.snapshotEvents.listen((snap) {
        if (snap.totalBytes > 0 && mounted) {
          setState(() => _uploadProgress = snap.bytesTransferred / snap.totalBytes);
        }
      });
      await task;

      final url = await storageRef.getDownloadURL();
      ref.read(authProvider.notifier).updatePreferences(avatarUrl: url);
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed (${e.code}). Try a smaller photo.')),
        );
      }
    }
    if (mounted) setState(() => _uploadProgress = null);
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.background,
        title: Text(
          'Delete account?',
          style: Theme.of(ctx).textTheme.titleLarge,
        ),
        content: Text(
          'This permanently deletes your account, mood logs, journal entries, and reminders.',
          style: Theme.of(ctx).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final error = await ref.read(authProvider.notifier).deleteAccount();
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final remote = ref.watch(remoteConfigProvider);
    final remState = ref.watch(remindersProvider);
    final analyticsLog = ref.watch(analyticsLogProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: 'Profile',
              helpTitle: 'Profile & Preferences',
              helpText:
                  'Set your name for greetings, manage AI reflection consent and notifications, or sign out and delete your account.',
              onBack: () => context.pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  // profile photo
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: AppColors.secondary.withValues(alpha: 0.15),
                        backgroundImage: user?.avatarUrl != null
                            ? NetworkImage(user!.avatarUrl!)
                            : null,
                        child: user?.avatarUrl == null
                            ? const Icon(Icons.person_outline)
                            : null,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _uploadProgress == null ? _pickAvatar : null,
                          child: const Text('Change photo'),
                        ),
                      ),
                    ],
                  ),
                  if (_uploadProgress != null) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: _uploadProgress),
                    const SizedBox(height: 4),
                    Text('Uploading ${(_uploadProgress! * 100).round()}%'),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    'Name',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Your name',
                    ),
                    onChanged: (val) => ref
                        .read(authProvider.notifier)
                        .updatePreferences(name: val),
                  ),
                  const SizedBox(height: 18),
                  const Divider(),
                  const SizedBox(height: 12),

                  Text(
                    'Weekly goal',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${user?.weeklyGoal ?? 5} days / week',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Row(
                        children: [3, 5, 7].map((goal) {
                          final selected = (user?.weeklyGoal ?? 5) == goal;
                          return Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: ChoiceChip(
                              label: Text('$goal'),
                              selected: selected,
                              checkmarkColor: AppColors.background,
                              selectedColor: AppColors.primary,
                              backgroundColor: AppColors.background,
                              labelStyle: TextStyle(
                                color: selected
                                    ? AppColors.background
                                    : AppColors.primary,
                              ),
                              onSelected: (_) => ref
                                  .read(authProvider.notifier)
                                  .updatePreferences(weeklyGoal: goal),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 12),

                  Text(
                    'Privacy',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: user?.aiConsent ?? true,
                    activeThumbColor: AppColors.secondary,
                    onChanged: (v) => ref
                        .read(authProvider.notifier)
                        .updatePreferences(aiConsent: v),
                    title: const Text('AI reflection prompt'),
                  ),
                  const Divider(),
                  const SizedBox(height: 12),

                  Text(
                    'Notifications',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: remState.notificationPermissionGranted,
                    activeThumbColor: AppColors.secondary,
                    onChanged: (v) => ref
                        .read(remindersProvider.notifier)
                        .setPermissionGranted(v),
                    title: const Text('Notification permission'),
                  ),
                  Text(
                    'Quiet hours: ${user?.quietHoursStart ?? 22}:00–${user?.quietHoursEnd ?? 7}:00 · Cap: ${user?.dailyReminderCap ?? 2}/day',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 12),

                  Text(
                    'Firebase & demo',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    FirebaseBootstrap.statusMessage,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: remote.aiPromptEnabled,
                    activeThumbColor: AppColors.secondary,
                    onChanged: (v) => ref
                        .read(remoteConfigProvider.notifier)
                        .toggleAiPrompt(v),
                    title: const Text('Remote Config: AI prompt'),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<AiFixedTestCase>(
                    initialValue: ref.watch(aiTestCaseProvider),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'AI evaluation test case',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: AiFixedTestCase.values
                        .map(
                          (tc) => DropdownMenuItem(
                            value: tc,
                            child: Text(
                              tc.label,
                              style: const TextStyle(fontSize: 13.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        ref.read(aiTestCaseProvider.notifier).state = val;
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () {
                      ref.read(moodsProvider.notifier).simulateNextSaveFailure =
                          true;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Next mood save will fail so you can demo retry.',
                          ),
                        ),
                      );
                    },
                    child: const Text('Simulate next mood save failure'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      if (FirebaseBootstrap.isFirebaseReady) {
                        // Forces a native crash; the report appears in the
                        // Crashlytics console on the next app launch.
                        FirebaseCrashlytics.instance.crash();
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Crashlytics needs Firebase. Running in mock mode.',
                          ),
                        ),
                      );
                    },
                    child: const Text('Test Crashlytics'),
                  ),
                  if (analyticsLog.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Analytics log',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    ...analyticsLog.take(4).map(
                          (e) => Text(
                            e,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                  ],
                  const SizedBox(height: 22),
                  OutlinedButton(
                    onPressed: () {
                      ref.read(authProvider.notifier).signOut();
                      context.go('/');
                    },
                    child: const Text('Sign out'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _confirmDeleteAccount(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.secondary,
                      side: const BorderSide(color: AppColors.secondary),
                    ),
                    child: const Text('Delete account'),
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
