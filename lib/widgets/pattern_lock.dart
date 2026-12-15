import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/pattern_utils.dart';

/// شبكة نقش 3×3. عند رفع الإصبع تستدعي [onCompleted] بقائمة العقد (0..8).
class PatternLock extends StatefulWidget {
  const PatternLock({
    super.key,
    required this.onCompleted,
    this.enabled = true,
    this.hasError = false,
    this.size = 280,
  });

  final ValueChanged<List<int>> onCompleted;
  final bool enabled;
  final bool hasError;
  final double size;

  @override
  State<PatternLock> createState() => _PatternLockState();
}

class _PatternLockState extends State<PatternLock> {
  final List<int> _nodes = [];
  Offset? _finger;

  double get _cell => widget.size / 3;

  Offset _center(int i) => Offset((i % 3 + 0.5) * _cell, (i ~/ 3 + 0.5) * _cell);

  int? _hit(Offset p) {
    for (var i = 0; i < 9; i++) {
      if ((p - _center(i)).distance <= _cell * 0.32) return i;
    }
    return null;
  }

  void _add(int node) {
    if (_nodes.contains(node)) return;
    if (_nodes.isNotEmpty) {
      final mid = intermediateNode(_nodes.last, node);
      if (mid != null && !_nodes.contains(mid)) _nodes.add(mid);
    }
    _nodes.add(node);
    HapticFeedback.selectionClick();
  }

  void _start(DragStartDetails d) {
    if (!widget.enabled) return;
    setState(() {
      _nodes.clear();
      final h = _hit(d.localPosition);
      if (h != null) _add(h);
      _finger = d.localPosition;
    });
  }

  void _update(DragUpdateDetails d) {
    if (!widget.enabled || _finger == null) return;
    setState(() {
      final h = _hit(d.localPosition);
      if (h != null) _add(h);
      _finger = d.localPosition;
    });
  }

  void _end(DragEndDetails d) {
    if (!widget.enabled || _finger == null) return;
    final result = List<int>.from(_nodes);
    setState(() => _finger = null);
    if (result.isNotEmpty) widget.onCompleted(result);
    // نُبقي الخط ظاهرًا لحظة (أحمر عند الخطأ) ثم نمسحه.
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(_nodes.clear);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: _start,
        onPanUpdate: _update,
        onPanEnd: _end,
        child: CustomPaint(
          painter: _PatternPainter(
            nodes: List<int>.from(_nodes),
            finger: _finger,
            activeColor: widget.hasError ? cs.error : cs.primary,
            idleColor: cs.outline,
          ),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter({
    required this.nodes,
    required this.finger,
    required this.activeColor,
    required this.idleColor,
  });

  final List<int> nodes;
  final Offset? finger;
  final Color activeColor;
  final Color idleColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 3;
    Offset center(int i) => Offset((i % 3 + 0.5) * cell, (i ~/ 3 + 0.5) * cell);

    final line = Paint()
      ..color = activeColor.withAlpha(180)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < nodes.length - 1; i++) {
      canvas.drawLine(center(nodes[i]), center(nodes[i + 1]), line);
    }
    if (nodes.isNotEmpty && finger != null) {
      canvas.drawLine(center(nodes.last), finger!, line);
    }

    for (var i = 0; i < 9; i++) {
      final active = nodes.contains(i);
      final c = center(i);
      if (active) {
        canvas.drawCircle(c, cell * 0.22, Paint()..color = activeColor.withAlpha(46));
      }
      canvas.drawCircle(
        c,
        active ? cell * 0.09 : cell * 0.065,
        Paint()..color = active ? activeColor : idleColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) => true;
}
