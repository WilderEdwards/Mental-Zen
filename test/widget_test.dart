import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/main.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/services/reflection_ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // A saved session would send the app straight to Today and break the launch
  // test, so every test starts from an empty device.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MoodEntry local date formatting', () {
    test('formats local date YYYY-MM-DD consistently across DST boundaries', () {
      final springForward = DateTime(2026, 3, 8, 23, 59);
      final fallBack = DateTime(2026, 11, 1, 0, 30);
      expect(MoodEntry.formatLocalDate(springForward), '2026-03-08');
      expect(MoodEntry.formatLocalDate(fallBack), '2026-11-01');
    });
  });

  group('Featured AI Logic & Fixed Test Cases', () {
    const service = ReflectionAiService();

    test('Case 1: Six days at 4 returns supportive generated prompt', () async {
      final res = await service.generatePrompt(
        aiConsent: true,
        remoteConfigEnabled: true,
        last7DaysMoods: const [],
        testCase: AiFixedTestCase.sixDaysAt4,
      );
      expect(res.isGenerated, isTrue);
      expect(res.prompt.length <= ReflectionPromptResult.maxPromptLength, isTrue);
      expect(res.prompt.toLowerCase().contains('improved'), isFalse);
    });

    test('Case 3 & 4: Fewer than 3 entries skip model and return fixed prompt', () async {
      final two = await service.generatePrompt(
        aiConsent: true,
        remoteConfigEnabled: true,
        last7DaysMoods: const [],
        testCase: AiFixedTestCase.twoEntries,
      );
      final zero = await service.generatePrompt(
        aiConsent: true,
        remoteConfigEnabled: true,
        last7DaysMoods: const [],
        testCase: AiFixedTestCase.zeroEntries,
      );
      final bank = ReflectionPromptResult.fixedBank.values.expand((list) => list);
      expect(two.isGenerated, isFalse);
      expect(bank, contains(two.prompt));
      expect(zero.isGenerated, isFalse);
      expect(bank, contains(zero.prompt));
    });

    test('Case 6 & 7: Timeout and unsafe clinical claim fall back to fixed prompt', () async {
      final timeoutRes = await service.generatePrompt(
        aiConsent: true,
        remoteConfigEnabled: true,
        last7DaysMoods: const [],
        testCase: AiFixedTestCase.timeoutOrError,
      );
      final blockedRes = await service.generatePrompt(
        aiConsent: true,
        remoteConfigEnabled: true,
        last7DaysMoods: const [],
        testCase: AiFixedTestCase.clinicalClaimBlocked,
      );
      final bank = ReflectionPromptResult.fixedBank.values.expand((list) => list);
      expect(timeoutRes.isGenerated, isFalse);
      expect(bank, contains(timeoutRes.prompt));
      expect(blockedRes.isGenerated, isFalse);
      expect(bank, contains(blockedRes.prompt));
    });
  });

  group('Reminder quiet hours', () {
    test('detects overnight quiet hours (22:00 to 07:00)', () {
      const lateNight = ReminderItem(
        id: '1',
        title: 'Late',
        localDate: '2026-12-02',
        hour: 23,
        minute: 0,
        enabled: true,
        type: 'mood',
      );
      const evening = ReminderItem(
        id: '2',
        title: 'Evening',
        localDate: '2026-12-02',
        hour: 19,
        minute: 0,
        enabled: true,
        type: 'mood',
      );
      expect(lateNight.isInQuietHours(quietStart: 22, quietEnd: 7), isTrue);
      expect(evening.isInQuietHours(quietStart: 22, quietEnd: 7), isFalse);
    });
  });

  group('Reflection summary never carries the entry text', () {
    final now = DateTime.now();
    final moods = [
      MoodEntry(localDate: '2026-11-24', rating: 4, timezone: 'America/New_York', updatedAt: now),
      MoodEntry(localDate: '2026-11-25', rating: 3, timezone: 'America/New_York', updatedAt: now),
      MoodEntry(localDate: '2026-11-26', rating: 2, timezone: 'America/New_York', updatedAt: now),
      MoodEntry(localDate: '2026-11-27', rating: 2, timezone: 'America/New_York', updatedAt: now),
    ];
    final journals = [
      JournalEntry(
        id: 'j-1',
        title: 'Morning',
        body: 'Private sentence one.',
        tags: const ['sleep', 'study'],
        revision: 1,
        updatedAt: now,
      ),
      JournalEntry(
        id: 'j-2',
        title: 'Late',
        body: 'Private sentence two.',
        tags: const ['sleep'],
        revision: 1,
        updatedAt: now,
      ),
    ];

    test('counts, average, direction, spread and the two busiest tags', () {
      final summary = MoodSummary.fromEntries(moods: moods, journals: journals);
      expect(summary.entryCount, 4);
      expect(summary.average, 2.8);
      expect(summary.direction, 'down');
      expect(summary.spread, 2);
      expect(summary.topTags, const ['sleep', 'study']);
      expect(summary.band, 'falling');
    });

    test('the payload has no title, body or note', () {
      final json = MoodSummary.fromEntries(moods: moods, journals: journals).toJson();
      expect(json.keys, containsAll(['entryCount', 'average', 'direction', 'spread', 'topTags', 'range']));
      expect(json.toString(), isNot(contains('Private')));
      expect(json.toString(), isNot(contains('Morning')));
    });

    test('the fixed bank holds twelve prompts and all of them pass the filter', () {
      final all = ReflectionPromptResult.fixedBank.values.expand((list) => list).toList();
      expect(all.length, 12);
      for (final prompt in all) {
        expect(ReflectionPromptResult.isSafePrompt(prompt), isTrue, reason: prompt);
      }
    });
  });

  testWidgets('App launches on First launch screen and navigates through Sign in to Today', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MentalZenApp()));
    await tester.pumpAndSettle();
    expect(find.text('Mental Zen'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsWidgets);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Make it yours'), findsOneWidget);

    await tester.tap(find.text('Continue to Today'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
  });
}
