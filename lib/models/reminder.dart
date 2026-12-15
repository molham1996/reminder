import 'package:flutter/material.dart';

import '../utils/dates.dart';

enum Repeat { none, daily, weekly }

enum ReminderCategory { work, study, personal, health, other }

enum ReminderPriority { high, medium, low }

const repeatLabels = <Repeat, String>{
  Repeat.none: 'مرة واحدة',
  Repeat.daily: 'يوميًا',
  Repeat.weekly: 'أسبوعيًا',
};

const categoryLabels = <ReminderCategory, String>{
  ReminderCategory.work: 'عمل',
  ReminderCategory.study: 'دراسة',
  ReminderCategory.personal: 'شخصي',
  ReminderCategory.health: 'صحة',
  ReminderCategory.other: 'أخرى',
};

const priorityLabels = <ReminderPriority, String>{
  ReminderPriority.high: 'مرتفعة',
  ReminderPriority.medium: 'متوسطة',
  ReminderPriority.low: 'منخفضة',
};

/// المفتاح = اسم الملف في res/raw، والقيمة = الاسم الظاهر.
const soundLabels = <String, String>{
  'bell': 'جرس',
  'beep': 'تنبيه سريع',
  'calm': 'هادئة',
  'alarm': 'إنذار',
};

/// القيمة التي تعني "إشعار فقط".
const silentSound = 'silent';

/// النص البديل للتذكير الخاص في الإشعار وشاشة القفل.
/// يجب أن يطابق النص في BootReceiver.kt.
const privateTitle = 'تذكير خاص';

Color priorityColor(ReminderPriority p) => switch (p) {
      ReminderPriority.high => const Color(0xFFE45B68),
      ReminderPriority.medium => const Color(0xFFE5A93D),
      ReminderPriority.low => const Color(0xFF39B98A),
    };

/// رقم إشعار الغفوة المرتبط بتذكير معيّن.
/// يجب أن يطابق `WakeReceiver.snoozeCode` في Kotlin.
int snoozeNotificationId(int id) => (id % 1000000000) + 1000000000;

T _byName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// تذكير واحد.
///
/// القاعدة المهمة: الغفوة **لا** تغيّر [at]. تُخزَّن في [snoozedUntil]
/// حتى يبقى التذكير المتكرر على موعده الأصلي.
class Reminder {
  Reminder({
    required this.id,
    required this.title,
    this.note = '',
    required this.at,
    this.repeat = Repeat.none,
    this.sound = 'bell',
    this.done = false,
    this.category = ReminderCategory.personal,
    this.priority = ReminderPriority.medium,
    this.snoozedUntil,
    this.isPrivate = false,
  });

  /// رقم جديد يصلح كرقم إشعار (أقل من مليار ليبقى مكان لرقم الغفوة).
  static int newId() => DateTime.now().millisecondsSinceEpoch % 1000000000;

  final int id;
  String title;
  String note;

  /// الموعد الأول (وأساس التكرار).
  DateTime at;
  Repeat repeat;
  String sound;

  /// للتذكير لمرة واحدة: منجز. للمتكرر: متوقف (السلسلة معطّلة).
  bool done;
  ReminderCategory category;
  ReminderPriority priority;

  /// موعد الغفوة الحالي إن وُجد.
  DateTime? snoozedUntil;

  /// تذكير خاص: يُخفى عنوانه وملاحظته من الإشعار وشاشة القفل.
  bool isPrivate;

  /// ما يظهر خارج التطبيق (إشعار، شاشة تنبيه فوق القفل).
  String get shownTitle => isPrivate ? privateTitle : title;
  String get shownNote => isPrivate ? '' : note;

  bool get silent => sound == silentSound;

  /// عدد أيام الخطوة: 0 مرة واحدة، 1 يومي، 7 أسبوعي.
  int get stepDays => switch (repeat) {
        Repeat.none => 0,
        Repeat.daily => 1,
        Repeat.weekly => 7,
      };

  /// المتكرر المتوقّف.
  bool get paused => repeat != Repeat.none && done;

  /// الموعد القادم للسلسلة بدون النظر للغفوة.
  DateTime? nextOccurrence([DateTime? from]) {
    final now = from ?? DateTime.now();
    if (repeat == Repeat.none) return at.isAfter(now) ? at : null;

    final step = stepDays;
    var t = at;
    if (t.isBefore(now)) {
      // نقفز دفعة واحدة (ناقص خطوة للأمان من فرق التوقيت الصيفي)
      final skip = (now.difference(t).inDays ~/ step) - 1;
      if (skip > 0) {
        t = DateTime(t.year, t.month, t.day + skip * step, t.hour, t.minute);
      }
    }
    while (!t.isAfter(now)) {
      t = DateTime(t.year, t.month, t.day + step, t.hour, t.minute);
    }
    return t;
  }

  /// أقرب موعد فعلي: الغفوة إن كانت أبكر، وإلا الموعد القادم.
  DateTime? nextTime([DateTime? from]) {
    final now = from ?? DateTime.now();
    final occurrence = nextOccurrence(now);
    final s = snoozedUntil;
    if (s != null && s.isAfter(now)) {
      if (occurrence != null && occurrence.isBefore(s)) return occurrence;
      return s;
    }
    return occurrence;
  }

  /// الموعد الذي يُعرض في البطاقة.
  DateTime displayTime([DateTime? from]) => nextTime(from) ?? at;

  /// فات وقته ولم يُنجز (لمرة واحدة فقط).
  bool isLateAt(DateTime now) =>
      !done && repeat == Repeat.none && !(snoozedUntil ?? at).isAfter(now);

  bool get isLate => isLateAt(DateTime.now());

  bool get isSnoozed {
    final s = snoozedUntil;
    return s != null && s.isAfter(DateTime.now());
  }

  /// هل يقع التذكير في هذا اليوم؟ (للعرض الأسبوعي)
  bool occursOn(DateTime day) {
    if (repeat == Repeat.none) {
      final s = snoozedUntil;
      return sameDay(at, day) || (s != null && sameDay(s, day));
    }
    if (dayOnly(day).isBefore(dayOnly(at))) return false;
    return repeat == Repeat.daily || at.weekday == day.weekday;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'note': note,
        'at': at.millisecondsSinceEpoch,
        'repeat': repeat.name,
        'sound': sound,
        'done': done,
        'category': category.name,
        'priority': priority.name,
        'private': isPrivate,
        if (snoozedUntil != null)
          'snoozedUntil': snoozedUntil!.millisecondsSinceEpoch,
      };

  factory Reminder.fromJson(Map<String, dynamic> j) {
    final snooze = j['snoozedUntil'];
    return Reminder(
      id: (j['id'] as num).toInt(),
      title: (j['title'] ?? '') as String,
      note: (j['note'] ?? '') as String,
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
      repeat: _byName(Repeat.values, j['repeat'], Repeat.none),
      sound: (j['sound'] ?? 'bell') as String,
      done: (j['done'] ?? false) as bool,
      category: _byName(
          ReminderCategory.values, j['category'], ReminderCategory.personal),
      priority: _byName(
          ReminderPriority.values, j['priority'], ReminderPriority.medium),
      isPrivate: (j['private'] ?? false) as bool,
      snoozedUntil: snooze == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((snooze as num).toInt()),
    );
  }
}
