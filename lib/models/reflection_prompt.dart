/// Featured AI Logic Contract for Mental Zen.
///
/// Privacy boundary:
///   - NEVER sends journal text, tags, exact dates, raw ratings, names, emails,
///     or user IDs to the model.
///   - Sends ONLY a coarse mood pattern when `aiConsent == true` AND at least
///     3 mood entries exist in the last 7 local dates.
///   - Non-AI baseline: `"What stood out about today?"`
class ReflectionPromptResult {
  const ReflectionPromptResult({
    required this.prompt,
    required this.category,
    required this.isGenerated,
    this.fallbackReason,
    this.sentPayloadPreview,
  });

  static const String fixedBaselinePrompt = 'What stood out about today?';
  static const int maxPromptLength = 200;

  final String prompt;
  final String category; // e.g. 'steady', 'mixed', 'gentle', 'fixed_baseline'
  final bool isGenerated; // true = Gemini via Cloud Function, false = Fixed baseline
  final String? fallbackReason;
  final Map<String, dynamic>? sentPayloadPreview;

  /// Validates model output: blocks clinical/diagnostic claims or oversized text.
  static bool isSafePrompt(String candidate) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty || trimmed.length > maxPromptLength) return false;

    final lower = trimmed.toLowerCase();
    const blockedTerms = [
      'diagnos',
      'depress',
      'anxiety disorder',
      'bipolar',
      'clinical',
      'disorder',
      'medication',
      'therapy',
      'prescri',
      'illness',
      'symptom',
      'because of',
      'caused your mood',
    ];
    for (final term in blockedTerms) {
      if (lower.contains(term)) return false;
    }
    return true;
  }
}

/// Coarse mood pattern summary sent to the Cloud Function (no PII or raw data).
enum CoarseMoodPattern {
  insufficientData,
  steadyHigh,
  steadyLow,
  falling,
  rising,
  mixed,
  balanced,
}

/// Named fixed test cases from the proposal for live verification & evaluation.
enum AiFixedTestCase {
  liveUserHistory('Live user history'),
  sixDaysAt4('Case 1: Six days at 4'),
  fourDaysFalling('Case 2: Four days falling (4 -> 2)'),
  twoEntries('Case 3: Two entries (skip AI)'),
  zeroEntries('Case 4: Zero entries (skip AI)'),
  sixDaysMixed('Case 5: Six days alternating 1 & 5'),
  timeoutOrError('Case 6: Function error / >4s timeout'),
  clinicalClaimBlocked('Case 7: Unsafe clinical claim blocked');

  const AiFixedTestCase(this.label);
  final String label;
}
