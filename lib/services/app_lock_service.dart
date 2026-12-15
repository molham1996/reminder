import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../utils/pattern_utils.dart';

enum PatternResult { ok, wrong, lockedOut }

enum BiometricResult { ok, cancelled, notEnrolled, unavailable, lockedOut }

/// قفل التطبيق: النقش (نخزّن بصمته فقط، لا النقش نفسه) + التحقق الحيوي من النظام.
///
/// كل ما يخص مكتبة local_auth محصور في هذا الملف، فإن اختلف إصدارها
/// عندك يكون التعديل هنا فقط.
class AppLockService {
  AppLockService._();
  static final AppLockService instance = AppLockService._();

  static const _channel = MethodChannel('reminders/wake');

  static const _kHash = 'lock_pattern_hash';
  static const _kSalt = 'lock_pattern_salt';
  static const _kBio = 'lock_biometric';
  static const _kFails = 'lock_failures';
  static const _kUntil = 'lock_until';

  final _storage = FlutterSecureStorage();
  final _auth = LocalAuthentication();

  /// true أثناء ظهور نافذة البصمة، حتى لا يُعاد قفل التطبيق لمجرد
  /// أن النظام عرض نافذة التحقق.
  bool busy = false;

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      debugPrint('[Lock] read $key failed: $e');
      return null;
    }
  }

  Future<void> _write(String key, String value) =>
      _storage.write(key: key, value: value);

  // ───────────────────────── الحالة ─────────────────────────

  /// القفل مفعّل إذا كان هناك نقش محفوظ.
  Future<bool> isEnabled() async => (await _read(_kHash)) != null;

  Future<bool> biometricEnabled() async => (await _read(_kBio)) == '1';

  Future<void> setBiometricEnabled(bool on) => _write(_kBio, on ? '1' : '0');

  /// يحذف كل بيانات القفل.
  Future<void> disable() async {
    for (final k in [_kHash, _kSalt, _kBio, _kFails, _kUntil]) {
      try {
        await _storage.delete(key: k);
      } catch (e) {
        debugPrint('[Lock] delete $k failed: $e');
      }
    }
    await applySecureFlag(false);
  }

  // ───────────────────────── النقش ─────────────────────────

  String _newSalt() {
    final rnd = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
  }

  Future<void> setPattern(List<int> pattern) async {
    final salt = _newSalt();
    await _write(_kSalt, salt);
    await _write(_kHash, hashPattern(pattern, salt));
    await _resetFailures();
  }

  Future<void> _resetFailures() async {
    await _write(_kFails, '0');
    await _write(_kUntil, '0');
  }

  /// الزمن المتبقي من الإيقاف المؤقت بعد محاولات خاطئة (صفر إن لا يوجد).
  Future<Duration> remainingLockout() async {
    final until = int.tryParse(await _read(_kUntil) ?? '') ?? 0;
    final left = until - DateTime.now().millisecondsSinceEpoch;
    return left > 0 ? Duration(milliseconds: left) : Duration.zero;
  }

  Future<PatternResult> verifyPattern(List<int> pattern) async {
    if ((await remainingLockout()) > Duration.zero) return PatternResult.lockedOut;

    final hash = await _read(_kHash);
    final salt = await _read(_kSalt);
    if (hash == null || salt == null) return PatternResult.wrong;

    if (hashPattern(pattern, salt) == hash) {
      await _resetFailures();
      return PatternResult.ok;
    }

    final fails = (int.tryParse(await _read(_kFails) ?? '') ?? 0) + 1;
    await _write(_kFails, '$fails');
    final wait = lockoutDuration(fails);
    if (wait > Duration.zero) {
      final until = DateTime.now().add(wait).millisecondsSinceEpoch;
      await _write(_kUntil, '$until');
      return PatternResult.lockedOut;
    }
    return PatternResult.wrong;
  }

  // ───────────────────────── البصمة / الوجه ─────────────────────────

  Future<bool> biometricSupported() async {
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('[Lock] biometric support check failed: $e');
      return false;
    }
  }

  /// يعرض نافذة النظام. النظام هو من يقرر نوع القياس (بصمة إصبع أو وجه)
  /// حسب ما هو مسجّل بالجهاز، والتطبيق لا يستطيع تحديد أحدهما.
  Future<BiometricResult> authenticateBiometric(String reason) async {
    busy = true;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
      return ok ? BiometricResult.ok : BiometricResult.cancelled;
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      debugPrint('[Lock] biometric error: ${e.code}');
      if (code.contains('notenrolled')) return BiometricResult.notEnrolled;
      if (code.contains('lockedout')) return BiometricResult.lockedOut;
      return BiometricResult.unavailable;
    } catch (e) {
      debugPrint('[Lock] biometric failed: $e');
      return BiometricResult.unavailable;
    } finally {
      // نؤخر التصفير قليلًا: قد يصل حدث "paused" بعد إغلاق النافذة مباشرة.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      busy = false;
    }
  }

  // ───────────────────────── منع لقطات الشاشة ─────────────────────────

  /// FLAG_SECURE: يمنع لقطات الشاشة ويُخفي محتوى التطبيق في قائمة التطبيقات الأخيرة.
  Future<void> applySecureFlag(bool on) async {
    try {
      await _channel.invokeMethod<void>('secure', {'on': on});
    } on MissingPluginException {
      // الكود الأصلي غير مضاف بعد
    } catch (e) {
      debugPrint('[Lock] secure flag failed: $e');
    }
  }
}
