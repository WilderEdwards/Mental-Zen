import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 03: First-time setup ("Make it yours").
class FirstTimeSetupScreen extends ConsumerStatefulWidget {
  const FirstTimeSetupScreen({super.key});

  @override
  ConsumerState<FirstTimeSetupScreen> createState() =>
      _FirstTimeSetupScreenState();
}

class _FirstTimeSetupScreenState extends ConsumerState<FirstTimeSetupScreen> {
  bool _remindersEnabled = true;
  bool _aiConsent = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            const PageHeader(
              title: 'Make it yours',
              helpTitle: 'First-Time Setup',
              helpText:
                  'Choose whether you want gentle reminders and optional reflection prompts. You can change these or delete your account anytime in Settings.',
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Your journal is private. Manage or delete in Settings.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _remindersEnabled,
                      activeThumbColor: AppColors.secondary,
                      onChanged: (v) => setState(() => _remindersEnabled = v),
                      title: Text(
                        'Daily reminders',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: const Text(
                        'Manage times later in Reminders.',
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _aiConsent,
                      activeThumbColor: AppColors.secondary,
                      onChanged: (v) => setState(() => _aiConsent = v),
                      title: Text(
                        'Reflection prompt',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: const Text(
                        'Uses mood pattern only, never journal text.',
                      ),
                    ),
                    const Divider(height: 1),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () {
                        ref.read(authProvider.notifier).completeSetup(
                              enableReminders: _remindersEnabled,
                              aiConsent: _aiConsent,
                            );
                        context.go('/today');
                      },
                      child: const Text('Continue to Today'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
