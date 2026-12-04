import 'package:flutter/material.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the non-clinical Crisis & Urgent Support sheet from any screen.
void showCrisisSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const FeatherIcon(
                  'phone-call',
                  size: 20,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: 10),
                Text(
                  'Urgent help',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Mental Zen is not monitored and does not provide clinical care. If you need immediate support, reach out below:',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('tel:988'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const FeatherIcon('phone', size: 16),
              label: const Text('Call or text 988 (US & Canada)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('https://www.crisistextline.org'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const FeatherIcon('message-circle', size: 16),
              label: const Text('Crisis Text Line (Text HOME to 741741)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('https://counselingcenter.gsu.edu'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const FeatherIcon('external-link', size: 16),
              label: const Text('GSU Counseling Center'),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    ),
  );
}
