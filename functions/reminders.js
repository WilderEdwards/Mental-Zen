'use strict';

/**
 * Reminder scheduling rules, kept as plain functions so the scheduled
 * function is a thin loop and the quiet hours and daily cap can be tested
 * without a device or a clock. The device schedules the same reminder
 * locally with flutter_local_notifications; this side exists so a push can
 * still arrive when the app has been killed.
 */

const MINUTES_IN_DAY = 24 * 60;

function zonedNow(now, timeZone) {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  });
  const parts = Object.fromEntries(
    formatter
      .formatToParts(now)
      .filter((part) => part.type !== 'literal')
      .map((part) => [part.type, part.value]),
  );
  const hour = Number(parts.hour) % 24;
  return {
    dateKey: `${parts.year}-${parts.month}-${parts.day}`,
    minutes: hour * 60 + Number(parts.minute),
  };
}

function isInQuietHours(hour, quietStart, quietEnd) {
  if (quietStart === quietEnd) return false;
  if (quietStart < quietEnd) return hour >= quietStart && hour < quietEnd;
  return hour >= quietStart || hour < quietEnd;
}

/**
 * True when the reminder's local time is inside the window that just closed.
 * A reminder at 19:00 is due at 19:00 and 19:14 for a fifteen minute window.
 */
function isDue(reminder, localNow, windowMinutes) {
  if (!reminder || reminder.enabled !== true) return false;
  if (!Number.isInteger(reminder.hour) || !Number.isInteger(reminder.minute)) return false;
  const dueAt = reminder.hour * 60 + reminder.minute;
  const elapsed = (localNow.minutes - dueAt + MINUTES_IN_DAY) % MINUTES_IN_DAY;
  return elapsed < windowMinutes;
}

/**
 * Decides the set of reminders that should push right now, already filtered by
 * the profile's switch, quiet hours and the daily cap.
 */
function dueReminders({ reminders, profile, localNow, sentToday = 0, windowMinutes = 15 }) {
  if (!profile || profile.remindersEnabled !== true) return [];
  const quietStart = Number.isInteger(profile.quietHoursStart) ? profile.quietHoursStart : 22;
  const quietEnd = Number.isInteger(profile.quietHoursEnd) ? profile.quietHoursEnd : 7;
  const cap = Number.isInteger(profile.dailyReminderCap) ? profile.dailyReminderCap : 2;

  const room = Math.max(0, cap - sentToday);
  if (room === 0) return [];

  return reminders
    .filter((reminder) => isDue(reminder, localNow, windowMinutes))
    .filter((reminder) => !isInQuietHours(reminder.hour, quietStart, quietEnd))
    .slice(0, room);
}

function notificationFor(reminder) {
  const isJournal = reminder.type === 'journal';
  return {
    title: isJournal ? 'A line for today' : 'How is today going?',
    body: isJournal
      ? 'One sentence is enough. Your entry stays private.'
      : 'Tap to log how you feel. It takes a few seconds.',
    route: isJournal ? '/journal/editor' : '/mood-check-in',
  };
}

module.exports = {
  MINUTES_IN_DAY,
  zonedNow,
  isInQuietHours,
  isDue,
  dueReminders,
  notificationFor,
};
