import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';

/// Featured AI Logic Contract for Mental Zen.
///
/// Privacy boundary:
///   - NEVER sends journal text, tags in full, exact ratings, names, emails or
///     user IDs to the model. The only thing that leaves the device is a
///     [MoodSummary]: entry count, average, direction, spread, the two most
///     frequent tags and the date range.
///   - Sends nothing at all unless `aiConsent == true` and at least three of the
///     last seven days have a check-in.
///   - Non-AI baseline: twelve fixed prompts, picked by mood band.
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

  /// Two prompts per band, matching `functions/reflection.js` exactly.
  static const Map<String, List<String>> fixedBank = {
    'steady': [
      'What small habit has been keeping your days steady this week?',
      'Which part of this week would you like to repeat next week?',
    ],
    'rising': [
      'What felt different over the last few days?',
      'What changed in the way you spent your time this week?',
    ],
    'falling': [
      'What is one gentle thing you could give yourself today?',
      'Where did this week feel heaviest, and who did you talk to?',
    ],
    'mixed': [
      'What helped you get through the harder moments this week?',
      'Which moment from this week would you like to hold on to?',
    ],
    'low': [
      'What is one small comfort you can arrange for yourself today?',
      'Who could you tell about how this week has felt?',
    ],
    'balanced': [
      'What moment from the past few days would you like to remember?',
      'What did you notice about yourself this week?',
    ],
  };

  final String prompt;
  final String category; // steady, rising, falling, mixed, low, balanced or fixed_baseline
  final bool isGenerated; // true = model or function, false = fixed bank
  final String? fallbackReason;
  final Map<String, dynamic>? sentPayloadPreview;

  static String fixedPromptFor(String band, int seed) {
    final bank = fixedBank[band] ?? fixedBank['balanced']!;
    return bank[seed.abs() % bank.length];
  }

  /// Validates model output: blocks clinical or causal claims, numbers and
  /// statements, and anything over the length cap. The function runs the same
  /// check server side, so this is the second of two layers.
  static bool isSafePrompt(String candidate) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty || trimmed.length > maxPromptLength) return false;
    if (!trimmed.endsWith('?')) return false;
    if (RegExp(r'[0-9]').hasMatch(trimmed)) return false;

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
      'your score',
      'your average',
    ];
    for (final term in blockedTerms) {
      if (lower.contains(term)) return false;
    }
    return true;
  }
}

/// The whole payload the function receives. Built on the device, checked again
/// on the server, and shown to the user in the "what we sent" preview.
class MoodSummary {
  const MoodSummary({
    required this.entryCount,
    required this.average,
    required this.direction,
    required this.spread,
    required this.topTags,
    required this.start,
    required this.end,
  });

  final int entryCount;
  final double average;
  final String direction; // up, down, flat
  final int spread;
  final List<String> topTags;
  final String start;
  final String end;

  Map<String, dynamic> toJson() => {
        'entryCount': entryCount,
        'average': average,
        'direction': direction,
        'spread': spread,
        'topTags': topTags,
        'range': {'start': start, 'end': end},
      };

  /// The band drives both the fixed bank and the model instruction.
  String get band {
    if (spread >= 3) return 'mixed';
    if (direction == 'down') return 'falling';
    if (direction == 'up') return 'rising';
    if (average >= 3.8) return 'steady';
    if (average <= 2.2) return 'low';
    return 'balanced';
  }

  static MoodSummary fromEntries({
    required List<MoodEntry> moods,
    List<JournalEntry> journals = const [],
  }) {
    final sorted = [...moods]..sort((a, b) => a.localDate.compareTo(b.localDate));
    final ratings = sorted.map((entry) => entry.rating).toList();

    final total = ratings.fold<int>(0, (sum, rating) => sum + rating);
    final average = double.parse((total / ratings.length).toStringAsFixed(1));
    final spread = ratings.reduce((a, b) => a > b ? a : b) -
        ratings.reduce((a, b) => a < b ? a : b);
    final delta = ratings.last - ratings.first;

    return MoodSummary(
      entryCount: ratings.length,
      average: average,
      direction: delta > 0 ? 'up' : (delta < 0 ? 'down' : 'flat'),
      spread: spread,
      topTags: _topTags(journals),
      start: sorted.first.localDate,
      end: sorted.last.localDate,
    );
  }

  /// Two most used tags from the past week. Tags are the one piece of journal
  /// content that leaves the device, and only as single words.
  static List<String> _topTags(List<JournalEntry> journals) {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final counts = <String, int>{};

    for (final entry in journals) {
      if (entry.isDeleted || entry.updatedAt.isBefore(cutoff)) continue;
      for (final raw in entry.tags) {
        final tag = _cleanTag(raw);
        if (tag.isEmpty) continue;
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }

    final ranked = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    return ranked.take(2).map((entry) => entry.key).toList();
  }

  static String _cleanTag(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 _-]'), '')
        .trim();
    final trimmed = cleaned.length > 24 ? cleaned.substring(0, 24) : cleaned;
    if (trimmed.isEmpty || !RegExp(r'^[a-z0-9]').hasMatch(trimmed)) return '';
    return trimmed;
  }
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
