import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 05: Mood check-in ("How do you feel?").
class MoodCheckInScreen extends ConsumerStatefulWidget {
  const MoodCheckInScreen({super.key});

  @override
  ConsumerState<MoodCheckInScreen> createState() => _MoodCheckInScreenState();
}

class _MoodCheckInScreenState extends ConsumerState<MoodCheckInScreen> {
  late int _selectedRating;
  late final TextEditingController _noteController;
  String? _errorMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(moodsProvider.notifier).todayMood;
    _selectedRating = existing?.rating ?? 4;
    _noteController = TextEditingController(text: existing?.note ?? '');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Color _colorForRating(int rating) {
    switch (rating) {
      case 1:
        return AppColors.primary;
      case 2:
        return const Color(0xFF814E64);
      case 3:
        return AppColors.secondary;
      case 4:
        return const Color(0xFFD397B6);
      case 5:
        return AppColors.tertiary;
      default:
        return AppColors.secondary;
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    final err = await ref.read(moodsProvider.notifier).saveTodayMood(
          rating: _selectedRating,
          note: _noteController.text,
        );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _errorMessage = err;
      });
      return;
    }
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Saved $_selectedRating/5 (${MoodEntry.labelFor(_selectedRating)}) for today.',
        ),
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final badgeColor = _colorForRating(_selectedRating);
    final label = MoodEntry.labelFor(_selectedRating);
    final darkText = _selectedRating >= 4;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: 'How do you feel?',
              helpTitle: 'Mood Check-In',
              helpText:
                  'Pick a rating from 1 to 5 for today. You can come back and update today’s check-in anytime.',
              onBack: () => context.pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Semantics(
                      label: 'Selected mood $_selectedRating out of 5, $label',
                      liveRegion: true,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: badgeColor,
                              boxShadow: [
                                BoxShadow(
                                  color: badgeColor.withValues(alpha: 0.45),
                                  blurRadius: 28,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                '$_selectedRating',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineLarge
                                    ?.copyWith(
                                      fontSize: 40,
                                      color: darkText
                                          ? AppColors.primary
                                          : AppColors.background,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            label,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: List.generate(5, (idx) {
                          final val = idx + 1;
                          final selected = val == _selectedRating;
                          return Expanded(
                            child: Semantics(
                              label: 'Mood $val, ${MoodEntry.labelFor(val)}',
                              selected: selected,
                              button: true,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(26),
                                onTap: () =>
                                    setState(() => _selectedRating = val),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppColors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(26),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '$val',
                                      style: TextStyle(
                                        fontFamily: AppTheme.serifFont,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: selected
                                            ? AppColors.background
                                            : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '1 · Struggling',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          '5 · Very good',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _noteController,
                      maxLines: 3,
                      maxLength: 140,
                      decoration: const InputDecoration(
                        labelText: 'Short note (optional)',
                        hintText: 'Anything worth noting...',
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.secondary),
                        ),
                        child: Row(
                          children: [
                            const FeatherIcon(
                              'alert-circle',
                              size: 18,
                              color: AppColors.secondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                        _errorMessage != null
                            ? 'Retry save check-in'
                            : 'Save check-in',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => context.pop(),
                      child: const Text(
                        'Back to Today',
                        style: TextStyle(
                          color: AppColors.mutedInk,
                        ),
                      ),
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
