package com.example.reminders

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

private fun MethodCall.int(key: String): Int = (argument<Any>(key) as Number).toInt()
private fun MethodCall.long(key: String): Long = (argument<Any>(key) as Number).toLong()

/**
 * جسر بين Flutter ونظام أندرويد.
 * يرث FlutterFragmentActivity لأن local_auth (البصمة) تتطلب FragmentActivity.
 * (اسم القناة نفسه في notification_service.dart). */
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reminders/wake")
            .setMethodCallHandler { call, result ->
                val ctx = applicationContext
                try {
                    when (call.method) {
                        "schedule" -> {
                            WakeReceiver.schedule(
                                ctx,
                                id = call.int("id"),
                                at = call.long("at"),
                                days = call.int("repeatDays"),
                                title = call.argument<String>("title") ?: "",
                                note = call.argument<String>("note") ?: "",
                                sound = call.argument<String>("sound") ?: "",
                                snooze = call.argument<Boolean>("snooze") ?: false
                            )
                            result.success(null)
                        }
                        "cancel" -> {
                            WakeReceiver.cancel(ctx, call.int("id"))
                            result.success(null)
                        }
                        // المعرّف الحقيقي للمنطقة الزمنية مثل Asia/Damascus
                        "timezone" -> result.success(TimeZone.getDefault().id)
                        // منع لقطات الشاشة وإخفاء التطبيق من قائمة التطبيقات الأخيرة
                        "secure" -> {
                            val on = call.argument<Boolean>("on") ?: false
                            runOnUiThread {
                                if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                                else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                            result.success(null)
                        }
                        "canOverlay" -> result.success(Settings.canDrawOverlays(ctx))
                        "openOverlay" -> {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName")
                                )
                            )
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("reminders_error", e.message, null)
                }
            }
    }
}
