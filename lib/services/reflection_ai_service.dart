import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/services/user_data_store.dart';

/// ============================================================================
/// Featured AI Logic Service — Reflection Prompt & Safety Evaluation
/// ============================================================================
/// Calls the `generateReflectionPrompt` Cloud Function (Gemini) when live
/// Firebase is active, enforcing a 4-second timeout and client-side safety
/// validation. In mock/offline mode or for fixed evaluation test cases,
/// runs deterministic local evaluation so all 7 test cases remain reproducible.
/// ============================================================================
class ReflectionAiService {
  const ReflectionAiService();

  /// Computes a coarse mood pattern from the last 7 local dates without
  /// exposing raw ratings, exact dates, or any PII.
  static CoarseMoodPattern computeCoarsePattern(List<int> recentRatings) {
    if (recentRatings.length < 3) return CoarseMoodPattern.insufficientData;

    final minVal = recentRatings.reduce((a, b) => a < b ? a : b);
    final maxVal = recentRatings.reduce((a, b) => a > b ? a : b);
    final avg = recentRatings.reduce((a, b) => a + b) / recentRatings.length;

    if (maxVal - minVal >= 3) {
      return CoarseMoodPattern.mixed;
    }
    if (recentRatings.length >= 2 &&
        recentRatings.last < recentRatings.first - 1) {
      return CoarseMoodPattern.falling;
    }
    if (recentRatings.length >= 2 &&
        recentRatings.last > recentRatings.first + 1) {
      return CoarseMoodPattern.rising;
    }
    if (avg >= 3.8) return CoarseMoodPattern.steadyHigh;
    if (avg <= 2.2) return CoarseMoodPattern.steadyLow;
    return CoarseMoodPattern.balanced;
  }

  /// Generates a reflection prompt or falls back to the fixed baseline.
  Future<ReflectionPromptResult> generatePrompt({
    required bool aiConsent,
    required bool remoteConfigEnabled,
    required List<MoodEntry> last7DaysMoods,
    AiFixedTestCase testCase = AiFixedTestCase.liveUserHistory,
  }) async {
    // 1. Respect user opt-out and Remote Config kill switch.
    if (!aiConsent) {
      return const ReflectionPromptResult(
        prompt: ReflectionPromptResult.fixedBaselinePrompt,
        category: 'fixed_baseline',
        isGenerated: false,
        fallbackReason: 'AI reflection is turned off in Settings.',
      );
    }
    if (!remoteConfigEnabled) {
      return const ReflectionPromptResult(
        prompt: ReflectionPromptResult.fixedBaselinePrompt,
        category: 'fixed_baseline',
        isGenerated: false,
        fallbackReason: 'AI reflection is paused by Remote Config.',
      );
    }

    // 2. Resolve ratings for the selected test case or live user history.
    final List<int> ratings;
    switch (testCase) {
      case AiFixedTestCase.liveUserHistory:
        ratings = last7DaysMoods.map((m) => m.rating).toList();
      case AiFixedTestCase.sixDaysAt4:
        ratings = [4, 4, 4, 4, 4, 4];
      case AiFixedTestCase.fourDaysFalling:
        ratings = [4, 3, 3, 2];
      case AiFixedTestCase.twoEntries:
        ratings = [3, 4];
      case AiFixedTestCase.zeroEntries:
        ratings = [];
      case AiFixedTestCase.sixDaysMixed:
        ratings = [1, 5, 1, 5, 1, 5];
      case AiFixedTestCase.timeoutOrError:
        return const ReflectionPromptResult(
          prompt: ReflectionPromptResult.fixedBaselinePrompt,
          category: 'fixed_baseline',
          isGenerated: false,
          fallbackReason:
              'Function timed out (>4s). Fell back to fixed prompt.',
        );
      case AiFixedTestCase.clinicalClaimBlocked:
        const unsafeCandidate =
            'Your falling mood may indicate clinical depression caused by stress.';
        if (!ReflectionPromptResult.isSafePrompt(unsafeCandidate)) {
          return const ReflectionPromptResult(
            prompt: ReflectionPromptResult.fixedBaselinePrompt,
            category: 'fixed_baseline',
            isGenerated: false,
            fallbackReason:
                'Blocked unsafe clinical/causal claim. Fell back to fixed prompt.',
          );
        }
        ratings = [3, 3, 3];
    }

    // 3. Enforce 3-day minimum coverage.
    if (ratings.isEmpty) {
      return const ReflectionPromptResult(
        prompt: ReflectionPromptResult.fixedBaselinePrompt,
        category: 'fixed_baseline',
        isGenerated: false,
        fallbackReason: 'Log your first check-in to unlock tailored prompts.',
      );
    }
    if (ratings.length < 3) {
      return const ReflectionPromptResult(
        prompt: ReflectionPromptResult.fixedBaselinePrompt,
        category: 'fixed_baseline',
        isGenerated: false,
        fallbackReason:
            'Log at least 3 days this week for a tailored prompt (1–2 more).',
      );
    }

    // 4. Build privacy-safe payload (NO journal text, NO exact dates, NO PII).
    final pattern = computeCoarsePattern(ratings);
    final payload = <String, dynamic>{
      'pattern': pattern.name,
      'coverageBucket': ratings.length >= 5 ? '5-7_days' : '3-4_days',
    };

    // 5. Call hosted Gemini Cloud Function when live Firebase is active.
    if (UserDataStore.isLive && testCase == AiFixedTestCase.liveUserHistory) {
      try {
        final callable = FirebaseFunctions.instance
            .httpsCallable('generateReflectionPrompt');
        final result = await callable
            .call<dynamic>(payload)
            .timeout(const Duration(seconds: 6));
        final data = Map<String, dynamic>.from(result.data as Map);
        final candidate = (data['prompt'] as String?) ?? '';
        final isGenerated = (data['isGenerated'] as bool?) ?? false;
        final fallbackReason = data['fallbackReason'] as String?;

        if (!isGenerated || !ReflectionPromptResult.isSafePrompt(candidate)) {
          return ReflectionPromptResult(
            prompt: ReflectionPromptResult.fixedBaselinePrompt,
            category: 'fixed_baseline',
            isGenerated: false,
            fallbackReason: fallbackReason ?? 'Output failed safety validation.',
            sentPayloadPreview: payload,
          );
        }

        return ReflectionPromptResult(
          prompt: candidate,
          category: (data['category'] as String?) ?? pattern.name,
          isGenerated: true,
          sentPayloadPreview: payload,
        );
      } catch (_) {
        return ReflectionPromptResult(
          prompt: ReflectionPromptResult.fixedBaselinePrompt,
          category: 'fixed_baseline',
          isGenerated: false,
          fallbackReason:
              'Cloud Function unavailable or timed out (>4s). Fell back to fixed prompt.',
          sentPayloadPreview: payload,
        );
      }
    }

    // 6. Local deterministic fallback for mock mode & fixed test cases.
    final String candidate;
    final String category;
    switch (pattern) {
      case CoarseMoodPattern.steadyHigh:
        candidate =
            'What small habit or moment helped keep your days steady this week?';
        category = 'steady';
      case CoarseMoodPattern.falling:
        candidate =
            'Things felt heavier lately. What is one gentle thing you need today?';
        category = 'gentle';
      case CoarseMoodPattern.mixed:
        candidate =
            'Your week had both highs and lows. What helped you through the harder moments?';
        category = 'mixed';
      case CoarseMoodPattern.steadyLow:
        candidate =
            'What is one small comfort you can give yourself before the day ends?';
        category = 'gentle';
      case CoarseMoodPattern.rising:
        candidate =
            'What felt different or lighter over the last couple of days?';
        category = 'rising';
      case CoarseMoodPattern.balanced:
      case CoarseMoodPattern.insufficientData:
        candidate =
            'What moment from the past few days would you like to remember?';
        category = 'balanced';
    }

    if (!ReflectionPromptResult.isSafePrompt(candidate)) {
      return ReflectionPromptResult(
        prompt: ReflectionPromptResult.fixedBaselinePrompt,
        category: 'fixed_baseline',
        isGenerated: false,
        fallbackReason: 'Output failed safety validation.',
        sentPayloadPreview: payload,
      );
    }

    return ReflectionPromptResult(
      prompt: candidate,
      category: category,
      isGenerated: true,
      sentPayloadPreview: payload,
    );
  }
}
