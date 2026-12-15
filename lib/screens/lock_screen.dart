import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../utils/pattern_utils.dart';
import '../widgets/pattern_lock.dart';

enum _Step { pattern, biometric }

/// شاشة القفل. الخطوات بالترتيب: النقش، ثم البصمة/الوجه (إن كانت مفعّلة).
/// لا يوجد زر "تجاوز" أو "نسيت النقش" عن قصد.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _lock = AppLockService.instance;

  _Step _step = _Step.pattern;
  bool _ready = false;
  bool _biometricRequired = false;
  bool _error = false;
  bool _checking = false;
  String? _message;
  Duration _wait = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    _biometricRequired = await _lock.biometricEnabled();
    await _refreshLockout();
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _refreshLockout() async {
    final left = await _lock.remainingLockout();
    if (!mounted) return;
    setState(() => _wait = left);
    if (left > Duration.zero) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      final left = await _lock.remainingLockout();
      if (!mounted) return;
      setState(() => _wait = left);
      if (left <= Duration.zero) t.cancel();
    });
  }

  Future<void> _onPattern(List<int> pattern) async {
    if (_wait > Duration.zero || _checking) return;
    if (pattern.length < patternMinNodes) {
      setState(() {
        _error = true;
        _message = 'اختر $patternMinNodes نقاط على الأقل';
      });
      return;
    }

    _checking = true;
    final result = await _lock.verifyPattern(pattern);
    _checking = false;
    if (!mounted) return;

    switch (result) {
      case PatternResult.ok:
        setState(() {
          _error = false;
          _message = null;
        });
        if (_biometricRequired) {
          await _askBiometric();
        } else {
          widget.onUnlocked();
        }
      case PatternResult.wrong:
        setState(() {
          _error = true;
          _message = 'النقش غير صحيح';
        });
      case PatternResult.lockedOut:
        await _refreshLockout();
        if (!mounted) return;
        setState(() {
          _error = true;
          _message = 'محاولات خاطئة كثيرة';
        });
    }
  }

  Future<void> _askBiometric() async {
    setState(() {
      _step = _Step.biometric;
      _message = null;
    });
    final result = await _lock.authenticateBiometric('أكّد هويتك لفتح التطبيق');
    if (!mounted) return;

    switch (result) {
      case BiometricResult.ok:
        widget.onUnlocked();
      case BiometricResult.cancelled:
        setState(() => _message = 'لم يتم التحقق. اضغط للمحاولة مرة أخرى.');
      case BiometricResult.notEnrolled:
        setState(() => _message =
            'لا توجد بصمة أو وجه مسجّل بالجوال. سجّل واحدًا من إعدادات الهاتف ثم أعد المحاولة.');
      case BiometricResult.lockedOut:
        setState(() =>
            _message = 'النظام أوقف التحقق الحيوي مؤقتًا بسبب محاولات كثيرة. انتظر قليلًا.');
      case BiometricResult.unavailable:
        setState(() => _message = 'التحقق بالبصمة أو الوجه غير متاح حاليًا على الجهاز.');
    }
  }

  String _formatWait(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return m > 0 ? '$m د ${s.toString().padLeft(2, '0')} ث' : '$s ث';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final total = _biometricRequired ? 2 : 1;
    final current = _step == _Step.pattern ? 1 : 2;
    final locked = _wait > Duration.zero;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 52, color: cs.primary),
                const SizedBox(height: 12),
                const Text('التطبيق مقفول',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('القفل $current من $total', style: TextStyle(color: cs.outline)),
                const SizedBox(height: 28),
                if (_step == _Step.pattern) ...[
                  Text(locked ? 'انتظر قبل المحاولة التالية' : 'ارسم النقش'),
                  const SizedBox(height: 14),
                  PatternLock(
                    enabled: !locked,
                    hasError: _error,
                    onCompleted: _onPattern,
                  ),
                ] else ...[
                  Icon(Icons.fingerprint, size: 90, color: cs.primary),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _askBiometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('التحقق بالبصمة أو الوجه'),
                  ),
                ],
                const SizedBox(height: 18),
                if (locked)
                  Text(
                    'محاولات خاطئة كثيرة. حاول بعد ${_formatWait(_wait)}',
                    style: TextStyle(color: cs.error),
                    textAlign: TextAlign.center,
                  )
                else if (_message != null)
                  Text(
                    _message!,
                    style: TextStyle(color: _error ? cs.error : cs.onSurface),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
