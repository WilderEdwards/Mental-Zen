import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/main.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/services/reflection_ai_service.dart';

void main() {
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
      expect(two.isGenerated, isFalse);
      expect(two.prompt, ReflectionPromptResult.fixedBaselinePrompt);
      expect(zero.isGenerated, isFalse);
      expect(zero.prompt, ReflectionPromptResult.fixedBaselinePrompt);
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
      expect(timeoutRes.isGenerated, isFalse);
      expect(timeoutRes.prompt, ReflectionPromptResult.fixedBaselinePrompt);
      expect(blockedRes.isGenerated, isFalse);
      expect(blockedRes.prompt, ReflectionPromptResult.fixedBaselinePrompt);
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

    test('quiet-hours reminders do not count toward daily cap', () {
      const items = [
        ReminderItem(
          id: 'q1',
          title: 'Quiet',
          localDate: '2026-12-02',
          hour: 23,
          minute: 0,
          enabled: true,
          type: 'mood',
        ),
        ReminderItem(
          id: 'd1',
          title: 'Day 1',
          localDate: '2026-12-02',
          hour: 10,
          minute: 0,
          enabled: true,
          type: 'mood',
        ),
        ReminderItem(
          id: 'd2',
          title: 'Day 2',
          localDate: '2026-12-02',
          hour: 19,
          minute: 0,
          enabled: true,
          type: 'journal',
        ),
      ];
      var counted = 0;
      var overCapCount = 0;
      for (final item in items) {
        final inQuiet = item.isInQuietHours(quietStart: 22, quietEnd: 7);
        if (item.enabled && !inQuiet) counted++;
        if (item.enabled && !inQuiet && counted > 2) overCapCount++;
      }
      expect(counted, 2);
      expect(overCapCount, 0);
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
