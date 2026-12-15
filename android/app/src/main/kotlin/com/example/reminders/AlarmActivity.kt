package com.example.reminders

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject

/**
 * شاشة التذكير فوق القفل.
 *
 * الدلالات (مطابقة لما يفعله التطبيق داخل Dart):
 *  - "تم" على تذكير لمرة واحدة  → done = true.
 *  - "تم" على تذكير متكرر        → يُلغى التنبيه الحالي فقط، والسلسلة تستمر.
 *  - "غفوة"                      → تُخزَّن في snoozedUntil ولا يتغير الموعد الأصلي.
 */
class AlarmActivity : Activity() {
    private var reminderId = 0
    private var repeatDays = 0
    private var titleText = ""
    private var noteText = ""
    private var soundName = ""
    private var player: MediaPlayer? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )
        show(intent)
    }

    // launchMode=singleInstance: تذكير جديد يصل والشاشة مفتوحة، فنحدّث محتواها.
    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            show(intent)
        }
    }

    private fun show(i: Intent) {
        stopSound()
        reminderId = i.getIntExtra("id", 0)
        repeatDays = i.getIntExtra("repeatDays", 0)
        titleText = i.getStringExtra("title") ?: ""
        noteText = i.getStringExtra("note") ?: ""
        soundName = i.getStringExtra("sound") ?: ""
        // الصوت هنا للغفوة فقط؛ الموعد الأصلي يصدر صوته من الإشعار (لا صوت مزدوج).
        if (i.getBooleanExtra("playSound", false)) playSound(soundName)
        setContentView(buildLayout())
    }

    private fun buildLayout(): LinearLayout {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.rgb(16, 23, 41))
            setPadding(40, 40, 40, 40)
        }
        root.addView(TextView(this).apply { text = "⏰"; textSize = 62f; gravity = Gravity.CENTER })
        root.addView(TextView(this).apply {
            text = titleText; textSize = 28f; setTextColor(Color.WHITE); gravity = Gravity.CENTER
            setPadding(0, 18, 0, 8)
        })
        root.addView(TextView(this).apply {
            text = noteText; textSize = 17f; setTextColor(0xFFB8C5E5.toInt()); gravity = Gravity.CENTER
            setPadding(0, 8, 0, 28)
        })
        root.addView(TextView(this).apply {
            text = "غفوة لمدة"; textSize = 15f; setTextColor(0xFFB8C5E5.toInt()); gravity = Gravity.CENTER
        })
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        for (minutes in listOf(5, 10, 15)) {
            val b = Button(this).apply {
                text = "$minutes د"
                setOnClickListener { snooze(minutes) }
            }
            row.addView(b, LinearLayout.LayoutParams(0, -2, 1f).apply { setMargins(4, 12, 4, 12) })
        }
        root.addView(row)
        root.addView(
            Button(this).apply {
                text = if (repeatDays == 0) "تم - إنهاء التذكير" else "تم - إيقاف هذا التنبيه"
                textSize = 18f
                setOnClickListener { markDone() }
            },
            LinearLayout.LayoutParams(-1, -2).apply { topMargin = 18 }
        )
        return root
    }

    // ───────────────────────── الصوت ─────────────────────────

    private fun playSound(name: String) {
        if (name.isEmpty() || name == "silent") return
        try {
            val res = resources.getIdentifier(name, "raw", packageName)
            if (res == 0) return
            val afd = resources.openRawResourceFd(res) ?: return
            player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
                prepare()
                start()
            }
        } catch (e: Exception) {
            Log.w("Reminders", "cannot play sound $name", e)
        }
    }

    private fun stopSound() {
        try {
            player?.stop()
        } catch (_: Exception) {
        }
        try {
            player?.release()
        } catch (_: Exception) {
        }
        player = null
    }

    // ───────────────────────── الحفظ المشترك مع Flutter ─────────────────────────

    /** يعدّل التذكير الحالي داخل JSON الذي يحفظه التطبيق (المفتاح بادئته flutter.). */
    private fun updateSaved(edit: (JSONObject) -> Unit) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val raw = prefs.getString("flutter.reminders_v1", null) ?: return
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (obj.optInt("id") == reminderId) {
                    edit(obj)
                    break
                }
            }
            prefs.edit().putString("flutter.reminders_v1", arr.toString()).apply()
        } catch (e: Exception) {
            Log.w("Reminders", "cannot update saved reminder", e)
        }
    }

    private fun clearNotifications() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(reminderId)
        nm.cancel(WakeReceiver.snoozeCode(reminderId))
    }

    // ───────────────────────── الأزرار ─────────────────────────

    private fun markDone() {
        stopSound()
        WakeReceiver.cancelSnooze(this, reminderId)
        if (repeatDays == 0) {
            WakeReceiver.cancel(this, reminderId)
            updateSaved {
                it.put("done", true)
                it.remove("snoozedUntil")
            }
        } else {
            updateSaved { it.remove("snoozedUntil") }
        }
        clearNotifications()
        finish()
    }

    private fun snooze(minutes: Int) {
        stopSound()
        val next = System.currentTimeMillis() + minutes * 60_000L
        updateSaved {
            it.put("snoozedUntil", next)
            if (repeatDays == 0) it.put("done", false)
        }
        clearNotifications()
        WakeReceiver.schedule(
            this, reminderId, next, repeatDays, titleText, noteText, soundName, snooze = true
        )
        finish()
    }

    override fun onDestroy() {
        stopSound()
        super.onDestroy()
    }
}
