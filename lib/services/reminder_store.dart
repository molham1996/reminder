import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/reminder.dart';

/// حفظ وقراءة التذكيرات.
///
/// ملاحظة: كود Kotlin (AlarmActivity / BootReceiver) يقرأ ويكتب نفس المفتاح
/// في ملف FlutterSharedPreferences. لذلك نستدعي reload() قبل كل قراءة،
/// وإلا نرى نسخة قديمة من الذاكرة المؤقتة.
class ReminderStore {
  static const _key = 'reminders_v1';
  static const _corruptKey = 'reminders_v1_corrupt';

  Future<List<Reminder>> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Reminder.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // لا نمسح بيانات المستخدم: نحتفظ بنسخة من النص التالف.
      debugPrint('[Reminders] corrupt data: $e');
      await prefs.setString(_corruptKey, raw);
      return [];
    }
  }

  Future<void> save(List<Reminder> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }
}
