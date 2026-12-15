package com.example.reminders

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log
import java.util.Calendar

/**
 * يعمل لحظة حلول وقت التذكير: يضيء الشاشة ويفتح شاشة التذكير.
 *
 * لكل تذكير منبّهان مستقلان في AlarmManager:
 *  - منبّه السلسلة (requestCode = id)       ← يتجدد تلقائيًا إن كان التذكير متكررًا
 *  - منبّه الغفوة  (requestCode = snoozeCode) ← مرة واحدة، ولا يلمس السلسلة أبدًا
 */
class WakeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: ""
        val note = intent.getStringExtra("note") ?: ""
        val sound = intent.getStringExtra("sound") ?: ""
        val days = intent.getIntExtra("repeatDays", 0)
        val at = intent.getLongExtra("at", 0L)
        val snooze = intent.getBooleanExtra("snooze", false)

        // 1) قفل تشغيل يُشعل الشاشة 30 ثانية
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            @Suppress("DEPRECATION")
            val wl = pm.newWakeLock(
                PowerManager.FULL_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    PowerManager.ON_AFTER_RELEASE,
                "reminders:wake"
            )
            wl.acquire(30_000)
        } catch (e: Exception) {
            Log.w(TAG, "wake lock failed", e)
        }

        // 2) شاشة التذكير فوق القفل.
        //    الصوت: إشعار المكتبة هو صاحبه للموعد الأصلي، أما الغفوة فتشغّله الشاشة نفسها.
        try {
            val a = Intent(context, AlarmActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
                .putExtra("id", id)
                .putExtra("title", title)
                .putExtra("note", note)
                .putExtra("sound", sound)
                .putExtra("repeatDays", days)
                .putExtra("playSound", snooze)
            context.startActivity(a)
        } catch (e: Exception) {
            Log.w(TAG, "cannot start AlarmActivity (overlay permission?)", e)
        }

        // 3) السلسلة المتكررة: نجدول الموعد التالي (الغفوة لا تُكرَّر)
        if (!snooze && days > 0 && at > 0) {
            schedule(
                context, id, nextAfter(at, days, System.currentTimeMillis()),
                days, title, note, sound, snooze = false
            )
        }
    }

    companion object {
        private const val TAG = "Reminders"
        private const val SNOOZE_OFFSET = 1_000_000_000

        /** يجب أن يطابق snoozeNotificationId في Dart. */
        fun snoozeCode(id: Int): Int = (id % 1_000_000_000) + SNOOZE_OFFSET

        private fun codeFor(id: Int, snooze: Boolean) = if (snooze) snoozeCode(id) else id

        /** أول موعد بعد [now] بخطوات [days] يوم مع الحفاظ على الساعة المحلية. */
        fun nextAfter(at: Long, days: Int, now: Long): Long {
            val cal = Calendar.getInstance().apply { timeInMillis = at }
            while (cal.timeInMillis <= now) cal.add(Calendar.DAY_OF_YEAR, days)
            return cal.timeInMillis
        }

        private fun pending(
            context: Context, id: Int, at: Long, days: Int,
            title: String, note: String, sound: String, snooze: Boolean
        ): PendingIntent {
            val i = Intent(context, WakeReceiver::class.java)
                .putExtra("id", id)
                .putExtra("at", at)
                .putExtra("repeatDays", days)
                .putExtra("title", title)
                .putExtra("note", note)
                .putExtra("sound", sound)
                .putExtra("snooze", snooze)
            return PendingIntent.getBroadcast(
                context, codeFor(id, snooze), i,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        /** منبّه دقيق (setAlarmClock) يعمل في وضع توفير الطاقة ولا يحتاج إذن SCHEDULE_EXACT_ALARM. */
        fun schedule(
            context: Context, id: Int, at: Long, days: Int,
            title: String, note: String, sound: String, snooze: Boolean
        ) {
            if (at <= System.currentTimeMillis()) return
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent()
            val show = PendingIntent.getActivity(
                context, codeFor(id, snooze), launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.setAlarmClock(
                AlarmManager.AlarmClockInfo(at, show),
                pending(context, id, at, days, title, note, sound, snooze)
            )
        }

        /** يلغي منبّه الغفوة فقط (السلسلة تبقى). */
        fun cancelSnooze(context: Context, id: Int) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(pending(context, id, 0L, 0, "", "", "", true))
        }

        /** يلغي منبّه السلسلة ومنبّه الغفوة معًا. */
        fun cancel(context: Context, id: Int) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(pending(context, id, 0L, 0, "", "", "", false))
            cancelSnooze(context, id)
        }
    }
}
