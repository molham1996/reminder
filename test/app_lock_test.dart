import 'package:flutter_test/flutter_test.dart';

import '../lib/models/reminder.dart';
import '../lib/utils/pattern_utils.dart';

void main() {
  group('intermediateNode', () {
    test('straight lines pass through the middle node', () {
      expect(intermediateNode(0, 2), 1);
      expect(intermediateNode(0, 6), 3);
      expect(intermediateNode(2, 8), 5);
      expect(intermediateNode(6, 8), 7);
      expect(intermediateNode(0, 8), 4); // قطر
      expect(intermediateNode(2, 6), 4); // قطر
      expect(intermediateNode(1, 7), 4);
      expect(intermediateNode(3, 5), 4);
    });

    test('neighbours and knight moves have no middle node', () {
      expect(intermediateNode(0, 1), isNull);
      expect(intermediateNode(0, 4), isNull);
      expect(intermediateNode(0, 5), isNull);
      expect(intermediateNode(1, 3), isNull);
      expect(intermediateNode(4, 4), isNull);
    });
  });

  group('hashPattern', () {
    test('is deterministic', () {
      expect(hashPattern([0, 1, 2, 5], 'salt'), hashPattern([0, 1, 2, 5], 'salt'));
    });

    test('differs by salt and by pattern (order matters)', () {
      final base = hashPattern([0, 1, 2, 5], 'salt');
      expect(hashPattern([0, 1, 2, 5], 'other'), isNot(base));
      expect(hashPattern([0, 1, 2, 4], 'salt'), isNot(base));
      expect(hashPattern([5, 2, 1, 0], 'salt'), isNot(base));
    });
  });

  group('lockoutDuration', () {
    test('no lockout before the free attempts run out', () {
      for (var i = 0; i < maxFreeAttempts; i++) {
        expect(lockoutDuration(i), Duration.zero);
      }
    });

    test('doubles from 30 seconds and is capped', () {
      expect(lockoutDuration(5), const Duration(seconds: 30));
      expect(lockoutDuration(6), const Duration(seconds: 60));
      expect(lockoutDuration(7), const Duration(seconds: 120));
      expect(lockoutDuration(100), const Duration(seconds: 3840));
    });
  });

  group('private reminders', () {
    Reminder make({bool isPrivate = false}) => Reminder(
          id: 1,
          title: 'سري',
          note: 'تفاصيل',
          at: DateTime(2026, 11, 20, 9),
          isPrivate: isPrivate,
        );

    test('public reminder shows its real text', () {
      final r = make();
      expect(r.shownTitle, 'سري');
      expect(r.shownNote, 'تفاصيل');
    });

    test('private reminder hides title and note outside the app', () {
      final r = make(isPrivate: true);
      expect(r.shownTitle, privateTitle);
      expect(r.shownNote, '');
      expect(r.title, 'سري'); // داخل التطبيق يبقى النص الحقيقي
    });

    test('flag survives json and defaults to false for old data', () {
      expect(Reminder.fromJson(make(isPrivate: true).toJson()).isPrivate, isTrue);
      final old = make().toJson()..remove('private');
      expect(Reminder.fromJson(old).isPrivate, isFalse);
    });
  });
}
