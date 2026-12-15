package com.example.reminders

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import org.json.JSONArray

/**
 * منبّهات AlarmManager تُمسح عند إعادة تشغيل الهاتف أو تحديث التطبيق.
 * مكتبة الإشعارات تعيد جدولة إشعاراتها وحدها، أما منبّهات إيقاظ الشاشة فنعيدها هنا
 * من نفس البيانات المحفوظة، دون الحاجة لفتح التطبيق.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != "android.intent.action.QUICKBOOT_POWERON"
        ) return

        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val raw = prefs.getString("flutter.reminders_v1", null) ?: return
            val arr = JSONArray(raw)
            val now = System.currentTimeMillis()

            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val sound = o.optString("sound", "bell")
                if (o.optBoolean("done", false) || sound == "silent") continue

                val id = o.optInt("id")
                // التذكير الخاص: لا نمرّر عنوانه ولا ملاحظته لشاشة التنبيه فوق القفل
                // (النص البديل يطابق privateTitle في reminder.dart)
                val isPrivate = o.optBoolean("private", false)
                val title = if (isPrivate) "تذكير خاص" else o.optString("title", "")
                val note = if (isPrivate) "" else o.optString("note", "")
                val at = o.optLong("at", 0L)
                val days = when (o.optString("repeat", "none")) {
                    "daily" -> 1
                    "weekly" -> 7
                    else -> 0
                }

                if (days > 0 && at > 0) {
                    WakeReceiver.schedule(
                        context, id, WakeReceiver.nextAfter(at, days, now),
                        days, title, note, sound, snooze = false
                    )
                } else if (days == 0 && at > now) {
                    WakeReceiver.schedule(context, id, at, 0, title, note, sound, snooze = false)
                }

                val snoozeAt = o.optLong("snoozedUntil", 0L)
                if (snoozeAt > now) {
                    WakeReceiver.schedule(context, id, snoozeAt, days, title, note, sound, snooze = true)
                }
            }
        } catch (e: Exception) {
            Log.w("Reminders", "boot reschedule failed", e)
        }
    }
}
