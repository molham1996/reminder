import 'package:flutter_test/flutter_test.dart';

import '../lib/models/reminder.dart';

void main() {
  // الثلاثاء 17 نوفمبر 2026، 12:00 ظهرًا
  final now = DateTime(2026, 11, 17, 12, 0);

  Reminder make({
    required DateTime at,
    Repeat repeat = Repeat.none,
    DateTime? snoozedUntil,
    bool done = false,
  }) =>
      Reminder(
        id: 1,
        title: 't',
        at: at,
        repeat: repeat,
        done: done,
        snoozedUntil: snoozedUntil,
      );

  group('nextTime', () {
    test('one-time in the past has no next time', () {
      expect(make(at: DateTime(2026, 11, 17, 11)).nextTime(now), isNull);
    });

    test('one-time in the future returns its own time', () {
      final at = DateTime(2026, 11, 17, 18);
      expect(make(at: at).nextTime(now), at);
    });

    test('daily rolls to the next day keeping hour and minute', () {
      final r = make(at: DateTime(2026, 1, 1, 8, 30), repeat: Repeat.daily);
      expect(r.nextTime(now), DateTime(2026, 11, 18, 8, 30));
    });

    test('weekly keeps the weekday', () {
      final r = make(at: DateTime(2026, 11, 10, 9), repeat: Repeat.weekly);
      final next = r.nextTime(now)!;
      expect(next, DateTime(2026, 11, 24, 9));
      expect(next.weekday, r.at.weekday);
    });

    test('very old daily reminder resolves quickly and correctly', () {
      final r = make(at: DateTime(2000, 1, 1, 7, 15), repeat: Repeat.daily);
      expect(r.nextTime(now), DateTime(2026, 11, 18, 7, 15));
    });
  });

  group('snooze', () {
    test('one-time: snooze becomes the next time', () {
      final snooze = DateTime(2026, 11, 17, 12, 10);
      final r = make(at: DateTime(2026, 11, 17, 11), snoozedUntil: snooze);
      expect(r.nextTime(now), snooze);
    });

    test('recurring: snooze never shifts the original schedule', () {
      final at = DateTime(2026, 1, 1, 8, 30);
      final snooze = DateTime(2026, 11, 17, 12, 10);
      final r = make(at: at, repeat: Repeat.daily, snoozedUntil: snooze);

      expect(r.nextTime(now), snooze); // التنبيه المؤجَّل أولًا
      expect(r.nextOccurrence(now), DateTime(2026, 11, 18, 8, 30)); // والسلسلة كما هي
      expect(r.at, at); // الموعد الأصلي لم يتغير
    });

    test('expired snooze is ignored', () {
      final r = make(
        at: DateTime(2026, 1, 1, 8, 30),
        repeat: Repeat.daily,
        snoozedUntil: DateTime(2026, 11, 17, 11, 0),
      );
      expect(r.nextTime(now), DateTime(2026, 11, 18, 8, 30));
    });
  });

  group('state', () {
    test('isLate only for unfinished one-time reminders', () {
      expect(make(at: DateTime(2026, 11, 17, 11)).isLateAt(now), isTrue);
      expect(make(at: DateTime(2026, 11, 17, 11), done: true).isLateAt(now), isFalse);
      expect(
        make(at: DateTime(2026, 1, 1, 8), repeat: Repeat.daily).isLateAt(now),
        isFalse,
      );
    });

    test('snoozed one-time is not late until the snooze passes', () {
      final r = make(
        at: DateTime(2026, 11, 17, 11),
        snoozedUntil: DateTime(2026, 11, 17, 12, 10),
      );
      expect(r.isLateAt(now), isFalse);
      expect(r.isLateAt(DateTime(2026, 11, 17, 12, 11)), isTrue);
    });

    test('paused means a done recurring reminder', () {
      expect(make(at: now, repeat: Repeat.daily, done: true).paused, isTrue);
      expect(make(at: now, done: true).paused, isFalse);
    });

    test('occursOn for weekly and daily', () {
      final weekly = make(at: DateTime(2026, 11, 10, 9), repeat: Repeat.weekly);
      expect(weekly.occursOn(DateTime(2026, 11, 24)), isTrue);
      expect(weekly.occursOn(DateTime(2026, 11, 25)), isFalse);
      expect(weekly.occursOn(DateTime(2026, 11, 3)), isFalse); // قبل البداية

      final daily = make(at: DateTime(2026, 11, 10, 9), repeat: Repeat.daily);
      expect(daily.occursOn(DateTime(2026, 12, 1)), isTrue);
    });
  });

  group('json', () {
    test('round trip keeps every field including snooze', () {
      final r = Reminder(
        id: 42,
        title: 'دواء',
        note: 'بعد الأكل',
        at: DateTime(2026, 11, 17, 9, 5),
        repeat: Repeat.weekly,
        sound: 'calm',
        done: true,
        category: ReminderCategory.health,
        priority: ReminderPriority.high,
        snoozedUntil: DateTime(2026, 11, 17, 9, 15),
      );
      final back = Reminder.fromJson(r.toJson());
      expect(back.toJson(), r.toJson());
    });

    test('unknown or missing values fall back to safe defaults', () {
      final r = Reminder.fromJson({
        'id': 7,
        'title': 'x',
        'at': DateTime(2026, 11, 17).millisecondsSinceEpoch,
        'repeat': 'monthly',
        'category': 'nope',
      });
      expect(r.repeat, Repeat.none);
      expect(r.category, ReminderCategory.personal);
      expect(r.priority, ReminderPriority.medium);
      expect(r.sound, 'bell');
      expect(r.snoozedUntil, isNull);
    });

    test('data written by the old version still loads', () {
      final r = Reminder.fromJson({
        'id': 1999999999,
        'title': 'old',
        'note': '',
        'at': 1700000000000,
        'repeat': 'daily',
        'sound': 'bell',
        'done': false,
      });
      expect(r.id, 1999999999);
      expect(r.snoozedUntil, isNull);
    });
  });
}
