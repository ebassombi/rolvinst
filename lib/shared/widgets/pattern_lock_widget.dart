import 'dart:math' as math;

import 'package:flutter/material.dart';

class PatternLockWidget extends StatefulWidget {
  final ValueChanged<List<int>> onCompleted;
  final VoidCallback? onTooShort;
  final bool enabled;
  final int minNodes;
  final String? helperText;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? lineColor;

  const PatternLockWidget({
    super.key,
    required this.onCompleted,
    this.onTooShort,
    this.enabled = true,
    this.minNodes = 4,
    this.helperText,
    this.activeColor,
    this.inactiveColor,
    this.lineColor,
  });

  @override
  State<PatternLockWidget> createState() => _PatternLockWidgetState();
}

class _PatternLockWidgetState extends State<PatternLockWidget> {
  final List<int> _pattern = [];
  Offset? _pointer;

  void _reset() {
    setState(() {
      _pattern.clear();
      _pointer = null;
    });
  }

  void _handlePoint(Offset local, double side) {
    if (!widget.enabled) return;
    final node = _nodeAt(local, side);
    if (node == null || _pattern.contains(node)) {
      setState(() => _pointer = local);
      return;
    }
    setState(() {
      _pattern.add(node);
      _pointer = local;
    });
  }

  int? _nodeAt(Offset local, double side) {
    if (local.dx < 0 || local.dy < 0 || local.dx > side || local.dy > side) {
      return null;
    }
    final cell = side / 3;
    final col = (local.dx / cell).floor();
    final row = (local.dy / cell).floor();
    if (col < 0 || col > 2 || row < 0 || row > 2) return null;
    return row * 3 + col + 1;
  }

  List<Offset> _centers(double side) {
    final cell = side / 3;
    return List.generate(9, (index) {
      final row = index ~/ 3;
      final col = index % 3;
      return Offset(cell * (col + .5), cell * (row + .5));
    });
  }

  void _finish(double side) {
    if (_pattern.length < widget.minNodes) {
      widget.onTooShort?.call();
      _reset();
      return;
    }
    widget.onCompleted(List<int>.unmodifiable(_pattern));
    _reset();
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.activeColor ?? Theme.of(context).colorScheme.primary;
    final inactiveColor = widget.inactiveColor ?? Theme.of(context).colorScheme.outlineVariant;
    final lineColor = widget.lineColor ?? activeColor;
    final foreground = Theme.of(context).colorScheme.onSurface;

    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight.isFinite ? constraints.maxHeight : constraints.maxWidth);
        final centers = _centers(side);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.helperText != null) ...[
              Text(
                widget.helperText!,
                style: TextStyle(color: foreground.withValues(alpha: .78)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
            ],
            GestureDetector(
              onPanStart: (details) => _handlePoint(details.localPosition, side),
              onPanUpdate: (details) => _handlePoint(details.localPosition, side),
              onPanEnd: (_) => _finish(side),
              child: SizedBox(
                width: side,
                height: side,
                child: Stack(
                  children: [
                    CustomPaint(
                      size: Size.square(side),
                      painter: _PatternPainter(
                        centers: centers,
                        pattern: _pattern,
                        pointer: _pointer,
                        lineColor: lineColor,
                        activeColor: activeColor,
                        inactiveColor: inactiveColor,
                      ),
                    ),
                    for (var i = 0; i < centers.length; i++)
                      Positioned(
                        left: centers[i].dx - side / 12,
                        top: centers[i].dy - side / 12,
                        width: side / 6,
                        height: side / 6,
                        child: Semantics(
                          label: 'Noeud ${i + 1}',
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _pattern.contains(i + 1)
                                  ? activeColor
                                  : Colors.transparent,
                              border: Border.all(
                                color: _pattern.contains(i + 1)
                                    ? activeColor
                                    : inactiveColor,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: TextButton(
                            onPressed: widget.enabled ? _reset : null,
                            child: const Text('Réinitialiser'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PatternPainter extends CustomPainter {
  final List<Offset> centers;
  final List<int> pattern;
  final Offset? pointer;
  final Color lineColor;
  final Color activeColor;
  final Color inactiveColor;

  _PatternPainter({
    required this.centers,
    required this.pattern,
    required this.pointer,
    required this.lineColor,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = lineColor.withValues(alpha: .85);

    final nodePaint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < pattern.length - 1; i++) {
      final a = centers[pattern[i] - 1];
      final b = centers[pattern[i + 1] - 1];
      canvas.drawLine(a, b, linePaint);
    }

    if (pointer != null && pattern.isNotEmpty) {
      canvas.drawLine(centers[pattern.last - 1], pointer!, linePaint..color = lineColor.withValues(alpha: .35));
    }

    for (var i = 0; i < centers.length; i++) {
      final center = centers[i];
      final selected = pattern.contains(i + 1);
      nodePaint.color = selected ? activeColor.withValues(alpha: .14) : inactiveColor.withValues(alpha: .12);
      canvas.drawCircle(center, size.width / 12, nodePaint);
      canvas.drawCircle(
        center,
        size.width / 12,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = selected ? activeColor : inactiveColor,
      );
      if (selected) {
        canvas.drawCircle(center, size.width / 24, Paint()..color = activeColor);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter oldDelegate) {
    return oldDelegate.pattern != pattern || oldDelegate.pointer != pointer;
  }
}
