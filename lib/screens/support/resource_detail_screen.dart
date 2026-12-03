import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:url_launcher/url_launcher.dart';

/// Wireframe 09: Resource details.
class ResourceDetailScreen extends ConsumerWidget {
  const ResourceDetailScreen({super.key, required this.resourceId});

  final String resourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final support = ref.watch(supportProvider);
    final res = support.resources.firstWhere(
      (r) => r.id == resourceId,
      orElse: () => support.resources.first,
    );
    final isSaved = support.savedIds.contains(res.id);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: res.title,
              helpTitle: 'Resource Details',
              helpText:
                  'Read about this resource, check who reviewed it, open the external source link, or save it to your list.',
              onBack: () => context.pop(),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${res.category} · ${res.durationLabel}',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: AppColors.secondary),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      res.description,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Source: ${res.sourceName} · Reviewed ${res.reviewDate}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final uri = Uri.parse(res.sourceUrl);
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      icon: const FeatherIcon('external-link', size: 16),
                      label: const Text('Open source link'),
                    ),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () => ref
                          .read(supportProvider.notifier)
                          .toggleSaved(res.id),
                      child: Text(
                        isSaved ? 'Saved in your list' : 'Save resource',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton(
                          onPressed: () => context.pop(),
                          child: const Text(
                            'Back to Support',
                            style: TextStyle(color: AppColors.mutedInk),
                          ),
                        ),
                        const Text('·'),
                        TextButton(
                          onPressed: () => context.push('/support/res-urgent'),
                          child: const Text(
                            'Urgent help',
                            style: TextStyle(color: AppColors.secondary),
                          ),
                        ),
                      ],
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
