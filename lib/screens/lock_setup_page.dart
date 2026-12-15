import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../utils/pattern_utils.dart';
import '../widgets/pattern_lock.dart';
import 'lock_screen.dart';

/// إعدادات القفل. إن كان القفل مفعّلًا نطلب فتحه أولًا قبل السماح بأي تغيير.
class LockSetupPage extends StatefulWidget {
  const LockSetupPage({super.key});

  @override
  State<LockSetupPage> createState() => _LockSetupPageState();
}

class _LockSetupPageState extends State<LockSetupPage> {
  final _lock = AppLockService.instance;

  bool _ready = false;
  bool _enabled = false;
  bool _biometric = false;
  bool _biometricSupported = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final enabled = await _lock.isEnabled();
    if (!mounted) return;

    if (enabled) {
      // لا نسمح بتغيير القفل قبل اجتياز القفل الحالي بكل خطواته.
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (ctx) => LockScreen(onUnlocked: () => Navigator.of(ctx).pop(true)),
        ),
      );
      if (!mounted) return;
      if (ok != true) {
        Navigator.of(context).pop();
        return;
      }
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await _lock.isEnabled();
    final bio = await _lock.biometricEnabled();
    final supported = await _lock.biometricSupported();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _biometric = bio;
      _biometricSupported = supported;
      _ready = true;
    });
  }

  Future<void> _setPattern() async {
    final pattern = await Navigator.of(context).push<List<int>>(
      MaterialPageRoute(builder: (_) => const _CreatePatternPage()),
    );
    if (pattern == null) return;
    await _lock.setPattern(pattern);
    await _lock.applySecureFlag(true);
    await _refresh();
    _snack('تم حفظ النقش');
  }

  Future<void> _toggleBiometric(bool on) async {
    if (on) {
      // نجرّبها فعليًا قبل التفعيل، حتى لا يُقفل المستخدم بخطوة لا تعمل.
      final result = await _lock.authenticateBiometric('أكّد لتفعيل القفل بالبصمة أو الوجه');
      if (result != BiometricResult.ok) {
        _snack(switch (result) {
          BiometricResult.notEnrolled => 'سجّل بصمة أو وجهًا من إعدادات الهاتف أولًا',
          BiometricResult.lockedOut => 'النظام أوقف التحقق الحيوي مؤقتًا، حاول لاحقًا',
          BiometricResult.cancelled => 'تم إلغاء التحقق، لم يتم التفعيل',
          _ => 'التحقق الحيوي غير متاح على هذا الجهاز',
        });
        return;
      }
    }
    await _lock.setBiometricEnabled(on);
    await _refresh();
  }

  Future<void> _disableAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إيقاف القفل؟'),
        content: const Text('سيُفتح التطبيق بدون أي رمز، وستظهر لقطات الشاشة من جديد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إيقاف')),
        ],
      ),
    );
    if (ok != true) return;
    await _lock.disable();
    await _refresh();
    _snack('تم إيقاف القفل');
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('قفل التطبيق')),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: Icon(_enabled ? Icons.lock : Icons.lock_open, color: cs.primary),
                    title: Text(_enabled ? 'القفل مفعّل' : 'القفل غير مفعّل'),
                    subtitle: const Text('اقفل التطبيق بنقش ثم ببصمة أو وجه'),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.pattern),
                  title: Text(_enabled ? 'تغيير النقش' : 'تعيين نقش (القفل الأول)'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _setPattern,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.fingerprint),
                  title: const Text('البصمة أو الوجه (القفل الثاني)'),
                  subtitle: Text(
                    !_enabled
                        ? 'عيّن النقش أولًا'
                        : _biometricSupported
                            ? 'النظام يحدد البصمة أو الوجه حسب المسجّل بجوالك'
                            : 'غير متاحة على هذا الجهاز',
                  ),
                  value: _biometric,
                  onChanged: (_enabled && _biometricSupported) ? _toggleBiometric : null,
                ),
                if (_enabled) ...[
                  const Divider(),
                  ListTile(
                    leading: Icon(Icons.lock_reset, color: cs.error),
                    title: Text('إيقاف القفل بالكامل', style: TextStyle(color: cs.error)),
                    onTap: _disableAll,
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'تنبيه: لا توجد طريقة لاسترجاع النقش. إن نسيته وأردت تجاوز القفل فعليك '
                  'حذف التطبيق وإعادة تثبيته، وستفقد التذكيرات.',
                  style: TextStyle(color: cs.outline, fontSize: 12),
                ),
              ],
            ),
    );
  }
}

/// رسم نقش جديد ثم تأكيده. يُرجع القائمة عند النجاح.
class _CreatePatternPage extends StatefulWidget {
  const _CreatePatternPage();

  @override
  State<_CreatePatternPage> createState() => _CreatePatternPageState();
}

class _CreatePatternPageState extends State<_CreatePatternPage> {
  List<int>? _first;
  bool _error = false;
  String _message = 'ارسم نقشًا جديدًا';

  void _onPattern(List<int> pattern) {
    if (pattern.length < patternMinNodes) {
      setState(() {
        _error = true;
        _message = 'اختر $patternMinNodes نقاط على الأقل، ثم حاول من جديد';
        _first = null;
      });
      return;
    }

    final first = _first;
    if (first == null) {
      setState(() {
        _first = pattern;
        _error = false;
        _message = 'أعد رسم النقش للتأكيد';
      });
      return;
    }

    if (patternKey(first) == patternKey(pattern)) {
      Navigator.of(context).pop(pattern);
    } else {
      setState(() {
        _first = null;
        _error = true;
        _message = 'النقشان غير متطابقين، ارسم نقشًا جديدًا';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('نقش جديد')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_message, style: TextStyle(color: _error ? cs.error : cs.onSurface)),
            const SizedBox(height: 24),
            PatternLock(hasError: _error, onCompleted: _onPattern),
          ],
        ),
      ),
    );
  }
}
