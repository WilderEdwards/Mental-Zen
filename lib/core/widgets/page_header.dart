import 'package:flutter/material.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/crisis_sheet.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';

/// Shared page header used across all 13 wireframe screens.
/// Every page includes a plain `?` (`help-circle`) icon button that opens
/// a short, plain-English explanation of what the page does.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.helpTitle,
    required this.helpText,
    this.onBack,
    this.trailing,
  });

  final String title;
  final String helpTitle;
  final String helpText;
  final VoidCallback? onBack;
  final Widget? trailing;

  void _showHelpSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 18),
                Row(
                  children: [
                    const FeatherIcon(
                      'help-circle',
                      size: 20,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        helpTitle,
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  helpText,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Got it'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
      child: Row(
        children: [
          if (onBack != null) ...[
            IconButton(
              onPressed: onBack,
              icon: const FeatherIcon('arrow-left', size: 20),
              tooltip: 'Back',
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: () => showCrisisSheet(context),
            tooltip: 'Urgent help',
            icon: const FeatherIcon(
              'phone-call',
              size: 19,
              color: AppColors.secondary,
            ),
          ),
          IconButton(
            onPressed: () => _showHelpSheet(context),
            tooltip: 'Page help',
            icon: const FeatherIcon(
              'help-circle',
              size: 21,
              color: AppColors.secondary,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 4),
            trailing!,
          ],
        ],
      ),
    );
  }
}
