import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/local_store.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app has no deployed backend, so these tests are the proof that writing
/// something survives the app being closed. They use the in-memory preferences
/// that `shared_preferences` ships for tests, which is why nothing here needs a
/// device or a plugin.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LocalStore', () {
    test('a check-in keeps its score, note and time', () async {
      final saved = MoodEntry(
        localDate: '2026-11-30',
        rating: 4,
        timezone: 'America/New_York',
        updatedAt: DateTime(2026, 11, 30, 18, 5),
        note: 'Walked after class.',
      );

      await LocalStore.saveMoods({'2026-11-30': saved});
      final loaded = await LocalStore.loadMoods();

      expect(loaded, isNotNull);
      final entry = loaded!['2026-11-30']!;
      expect(entry.rating, 4);
      expect(entry.note, 'Walked after class.');
      expect(entry.timezone, 'America/New_York');
      expect(entry.updatedAt, DateTime(2026, 11, 30, 18, 5));
    });

    test('an out-of-range score on disk is dropped, not trusted', () async {
      SharedPreferences.setMockInitialValues({
        'mz.moods.v1':
            '{"2026-11-30":{"rating":9,"timezone":"UTC","updatedAt":"2026-11-30T10:00:00.000"}}',
      });

      final loaded = await LocalStore.loadMoods();

      expect(loaded, isNotNull);
      expect(loaded, isEmpty);
    });

    test('a journal entry keeps its revision and soft delete', () async {
      final saved = JournalEntry(
        id: 'j-1',
        title: 'Morning',
        body: 'Tea before the phone.',
        tags: const ['calm', 'morning'],
        revision: 3,
        updatedAt: DateTime(2026, 11, 29, 7, 30),
        deletedAt: DateTime(2026, 11, 30, 9),
      );

      await LocalStore.saveJournal([saved]);
      final loaded = await LocalStore.loadJournal();

      expect(loaded, isNotNull);
      final entry = loaded!.single;
      expect(entry.id, 'j-1');
      expect(entry.body, 'Tea before the phone.');
      expect(entry.tags, ['calm', 'morning']);
      expect(entry.revision, 3);
      expect(entry.isDeleted, isTrue);
    });

    test('a reminder keeps its time and enabled flag', () async {
      final saved = ReminderItem(
        id: 'rem-9',
        title: 'Midday pause',
        localDate: '2026-12-02',
        hour: 13,
        minute: 30,
        enabled: false,
        type: 'mood',
      );

      await LocalStore.saveReminders([saved]);
      final loaded = await LocalStore.loadReminders();

      expect(loaded!.single.hour, 13);
      expect(loaded.single.minute, 30);
      expect(loaded.single.enabled, isFalse);
      expect(loaded.single.formattedTime, '1:30 PM');
    });

    test('saved resources survive as a set', () async {
      await LocalStore.saveSavedResources({'res-breathing', 'res-campus'});

      final loaded = await LocalStore.loadSavedResources();

      expect(loaded, {'res-breathing', 'res-campus'});
    });

    test('the profile remembers the session and its preferences', () async {
      const profile = UserProfile(
        uid: 'mock-uid-1',
        email: 'adi@student.gsu.edu',
        name: 'Adi',
        aiConsent: false,
        dailyReminderCap: 1,
        hasCompletedSetup: true,
      );

      await LocalStore.saveProfile(profile);
      final loaded = await LocalStore.loadProfile();

      expect(loaded, isNotNull);
      expect(loaded!.email, 'adi@student.gsu.edu');
      expect(loaded.aiConsent, isFalse);
      expect(loaded.dailyReminderCap, 1);
      expect(loaded.hasCompletedSetup, isTrue);
    });

    test('signing out ends the session but keeps the profile', () async {
      await LocalStore.saveProfile(
        const UserProfile(
          uid: 'mock-uid-1',
          email: 'adi@student.gsu.edu',
          name: 'Adi',
        ),
      );
      await LocalStore.setSignedIn(true);

      await LocalStore.setSignedIn(false);

      expect(await LocalStore.isSignedIn(), isFalse);
      expect((await LocalStore.loadProfile())?.name, 'Adi');
    });

    test('deleting the account erases everything the app wrote', () async {
      await LocalStore.saveProfile(
        const UserProfile(uid: 'mock-uid-1', email: 'adi@student.gsu.edu'),
      );
      await LocalStore.saveMoods({
        '2026-11-30': MoodEntry(
          localDate: '2026-11-30',
          rating: 3,
          timezone: 'UTC',
          updatedAt: DateTime(2026, 11, 30),
        ),
      });
      await LocalStore.saveJournal(const []);
      await LocalStore.saveSavedResources({'res-grounding'});
      await LocalStore.setSignedIn(true);

      await LocalStore.clearAll();

      expect(await LocalStore.loadProfile(), isNull);
      expect(await LocalStore.isSignedIn(), isFalse);
      expect(await LocalStore.loadMoods(), isNull);
      expect(await LocalStore.loadJournal(), isNull);
      expect(await LocalStore.loadSavedResources(), isNull);
    });
  });

  group('providers keep their data across a restart', () {
    test('a check-in saved in one session is there in the next', () async {
      final today = MoodEntry.formatLocalDate(DateTime.now());

      final firstRun = ProviderContainer();
      addTearDown(firstRun.dispose);
      final error =
          await firstRun.read(moodsProvider.notifier).saveTodayMood(
                rating: 5,
                note: 'Second cup of tea helped.',
              );
      expect(error, isNull);
      // The write is fire and forget, so give it a beat to land.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final secondRun = ProviderContainer();
      addTearDown(secondRun.dispose);
      secondRun.read(moodsProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final restored = secondRun.read(moodsProvider)[today];
      expect(restored, isNotNull);
      expect(restored!.rating, 5);
      expect(restored.note, 'Second cup of tea helped.');
      // The demo week is still there around it, so the chart is not empty.
      expect(secondRun.read(moodsProvider).length, greaterThan(1));
    });

    test('a reminder deleted in one session stays deleted', () async {
      final firstRun = ProviderContainer();
      addTearDown(firstRun.dispose);
      firstRun.read(remindersProvider.notifier).deleteReminder('rem-1');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final secondRun = ProviderContainer();
      addTearDown(secondRun.dispose);
      secondRun.read(remindersProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final ids =
          secondRun.read(remindersProvider).items.map((r) => r.id).toList();
      expect(ids, isNot(contains('rem-1')));
    });

    test('signing out and back in shows the same writing', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final today = MoodEntry.formatLocalDate(DateTime.now());

      Future<bool> signIn() => container.read(authProvider.notifier).signIn(
            email: 'adi@student.gsu.edu',
            password: 'secret1',
          );
      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await signIn(), isTrue);
      await settle();

      await container.read(moodsProvider.notifier).saveTodayMood(rating: 2);
      await settle();

      container.read(authProvider.notifier).signOut();
      await settle();
      expect(container.read(moodsProvider), isEmpty);

      expect(await signIn(), isTrue);
      await settle();

      expect(container.read(moodsProvider)[today]?.rating, 2);
    });
  });
}
