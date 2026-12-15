import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import 'lock_screen.dart';

/// يغلّف التطبيق: يقفله عند الفتح، ويعيد قفله كلما ذهب للخلفية.
/// عند القفل لا يُبنى [child] أصلًا، فلا يبقى محتوى التذكيرات في الذاكرة المرئية.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final _lock = AppLockService.instance;

  bool _loading = true;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _init() async {
    final enabled = await _lock.isEnabled();
    await _lock.applySecureFlag(enabled);
    if (!mounted) return;
    setState(() {
      _locked = enabled;
      _loading = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // أثناء نافذة البصمة (busy) لا نعيد القفل، وإلا دخلنا حلقة لا تنتهي.
    if (state == AppLifecycleState.paused && !_loading && !_lock.busy) {
      _relock();
    }
  }

  Future<void> _relock() async {
    final enabled = await _lock.isEnabled();
    if (!mounted || !enabled) return;
    setState(() => _locked = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_locked) {
      return LockScreen(onUnlocked: () => setState(() => _locked = false));
    }
    return widget.child;
  }
}
