import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/reminder.dart';

/// النقطة الوحيدة التي نتعامل منها مع مكتبة الإشعارات وكود أندرويد الأصلي.
///
/// توزيع المسؤوليات (لتفادي الصوت المزدوج):
///  * الإشعار (المكتبة) هو صاحب الصوت لموعد التذكير الأصلي.
///  * طبقة Kotlin تُضيء الشاشة وتفتح شاشة التذكير فقط.
///  * الغفوة لتذكير بصوت: تتولاها Kotlin وحدها (وتشغّل الصوت بنفسها).
///  * الغفوة لتذكير صامت: إشعار من المكتبة فقط.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channel = MethodChannel('reminders/wake');
  static const _testNotificationId = 2147483000;
  static const _silentChannelId = 'rem_silent';
  static const _silentChannelName = 'تذكير - إشعار فقط';

  final _plugin = FlutterLocalNotificationsPlugin();
  final _vibration = Int64List.fromList([0, 500, 250, 500, 250, 800]);

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  void _log(String where, Object error) =>
      debugPrint('[Reminders] $where: $error');

  // ───────────────────────── التهيئة ─────────────────────────

  Future<void> init() async {
    tzdata.initializeTimeZones();
    await _setLocalTimezone();

    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ));

    final android = _android;
    for (final e in soundLabels.entries) {
      await android?.createNotificationChannel(AndroidNotificationChannel(
        'rem_${e.key}',
        'تذكير - ${e.value}',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(e.key),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: _vibration,
        enableLights: true,
      ));
    }
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      _silentChannelId,
      _silentChannelName,
      importance: Importance.high,
      playSound: false,
      enableVibration: false,
    ));
    await android?.requestNotificationsPermission();
  }

  /// المنطقة الزمنية: نسأل أندرويد مباشرة عن المعرّف الحقيقي (Asia/Damascus مثلًا).
  /// وإن لم يتوفر الكود الأصلي نلجأ للتخمين بالفرق + الاختصار.
  Future<void> _setLocalTimezone() async {
    final name = await _native<String>('timezone');
    if (name != null) {
      try {
        tz.setLocalLocation(tz.getLocation(name));
        return;
      } catch (e) {
        _log('timezone "$name"', e);
      }
    }
    _guessTimezoneByOffset();
  }

  void _guessTimezoneByOffset() {
    final now = DateTime.now();
    final nowUtc = tz.TZDateTime.now(tz.UTC);
    tz.Location? offsetOnly;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      final t = tz.TZDateTime.from(nowUtc, loc);
      if (t.timeZoneOffset != now.timeZoneOffset) continue;
      if (t.timeZoneName == now.timeZoneName) {
        tz.setLocalLocation(loc);
        return;
      }
      offsetOnly ??= loc;
    }
    if (offsetOnly != null) tz.setLocalLocation(offsetOnly);
  }

  // ───────────────────────── الجسر لأندرويد ─────────────────────────

  /// يستدعي الكود الأصلي. يرجع null إن لم يكن مثبّتًا أو فشل الاستدعاء.
  Future<T?> _native<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null; // سكربت التجهيز لم يُشغَّل بعد
    } catch (e) {
      _log('native $method', e);
      return null;
    }
  }

  Future<void> _nativeSchedule(Reminder r, DateTime when,
      {required bool snooze}) async {
    await _native<Object>('schedule', {
      'id': r.id,
      'title': r.shownTitle,
      'note': r.shownNote,
      'sound': r.sound,
      'at': when.millisecondsSinceEpoch,
      'repeatDays': r.stepDays,
      'snooze': snooze,
    });
  }

  Future<bool> canDrawOverlay() async =>
      await _native<bool>('canOverlay') ?? true;

  Future<void> openOverlaySettings() async {
    await _native<Object>('openOverlay');
  }

  // ───────────────────────── شكل الإشعار ─────────────────────────

  static const _silentDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _silentChannelId,
      _silentChannelName,
      importance: Importance.high,
      priority: Priority.high,
      playSound: false,
      enableVibration: false,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  NotificationDetails _details(Reminder r) {
    if (r.silent) return _silentDetails;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'rem_${r.sound}',
        'تذكير - ${soundLabels[r.sound] ?? r.sound}',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(r.sound),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: _vibration,
        visibility: NotificationVisibility.public,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.alarm,
        ticker: r.shownTitle,
      ),
    );
  }

  // ───────────────────────── الجدولة ─────────────────────────

  /// يجدول التذكير كاملًا: الموعد القادم للسلسلة + الغفوة الحالية إن وُجدت.
  Future<void> schedule(Reminder r) async {
    await cancel(r.id);
    if (r.done) return;

    final now = DateTime.now();
    final next = r.nextOccurrence(now);
    if (next != null) {
      await _scheduleNotification(r.id, r, next, repeating: true);
      if (!r.silent) await _nativeSchedule(r, next, snooze: false);
    }

    final snooze = r.snoozedUntil;
    if (snooze != null && snooze.isAfter(now)) {
      if (r.silent) {
        await _scheduleNotification(snoozeNotificationId(r.id), r, snooze,
            repeating: false);
      } else {
        await _nativeSchedule(r, snooze, snooze: true);
      }
    }
  }

  Future<void> _scheduleNotification(
    int id,
    Reminder r,
    DateTime when, {
    required bool repeating,
  }) async {
    final DateTimeComponents? match = !repeating
        ? null
        : switch (r.repeat) {
            Repeat.daily => DateTimeComponents.time,
            Repeat.weekly => DateTimeComponents.dayOfWeekAndTime,
            Repeat.none => null,
          };

    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id,
          r.shownTitle,
          r.shownNote.isEmpty ? 'حان وقت التذكير' : r.shownNote,
          tz.TZDateTime.from(when, tz.local),
          _details(r),
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: match,
        );

    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      _log('exact schedule failed, falling back to inexact', e);
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e2) {
        _log('inexact schedule failed', e2);
      }
    }
  }

  /// يلغي كل ما يخص التذكير: إشعار السلسلة، إشعار الغفوة، ومنبّهات Kotlin.
  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id);
      await _plugin.cancel(snoozeNotificationId(id));
    } catch (e) {
      _log('cancel', e);
    }
    await _native<Object>('cancel', {'id': id});
  }

  /// إذن المنبّه الدقيق (أندرويد 12+): نطلبه عند الحاجة فقط، لا عند فتح التطبيق.
  Future<void> ensureExactAlarmPermission() async {
    try {
      final android = _android;
      if (android == null) return;
      if (await android.canScheduleExactNotifications() ?? true) return;
      await android.requestExactAlarmsPermission();
    } catch (e) {
      _log('exact alarm permission', e);
    }
  }

  Future<void> showTest(Reminder r) async {
    try {
      await _plugin.show(
        _testNotificationId,
        r.shownTitle.isEmpty ? 'تجربة التذكير' : r.shownTitle,
        'هكذا سيظهر الإشعار',
        _details(r),
      );
    } catch (e) {
      _log('test notification', e);
    }
  }
}
