import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/momentum_theme.dart';

/// Full-screen wait: the animated mark, then the wordmark.
class MomentumLoading extends StatelessWidget {
  const MomentumLoading({
    super.key,
    this.markWidth = 180,
    this.caption,
  });

  final double markWidth;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final caption = this.caption;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MomentumMark(width: markWidth, animate: true),
          const SizedBox(height: 28),
          const Text(
            'MOMENTUM',
            style: TextStyle(
              letterSpacing: 4.2,
              fontWeight: FontWeight.w600,
              fontSize: 15,
              color: MomentumColors.paper,
            ),
          ),
          if (caption != null && caption.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.4,
                color: MomentumColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The speed-line M. [animate] runs the loading performance: each stroke
/// fires in order, a spark runs the mark, then the whole logo blinks.
class MomentumMark extends StatefulWidget {
  const MomentumMark({
    super.key,
    this.width = 220,
    this.animate = false,
  });

  final double width;
  final bool animate;

  static const aspect = 1024 / 721;

  @override
  State<MomentumMark> createState() => _MomentumMarkState();
}

class _MomentumMarkState extends State<MomentumMark> with SingleTickerProviderStateMixin {
  static ui.Image? _image;
  static Future<ui.Image>? _loading;

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (widget.animate) _controller.repeat();
    _ensureImage();
  }

  @override
  void didUpdateWidget(MomentumMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  Future<void> _ensureImage() async {
    if (_image != null) {
      if (mounted) setState(() {});
      return;
    }
    _loading ??= () async {
      final data = await rootBundle.load('assets/brand/momentum_mark.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      return frame.image;
    }();
    try {
      final image = await _loading!;
      _image = image;
      if (mounted) setState(() {});
    } catch (_) {
      _loading = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Momentum',
      child: SizedBox(
        width: widget.width,
        height: widget.width / MomentumMark.aspect,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final time = widget.animate ? _controller.value : 0.0;
            final kick = widget.animate ? _flashAmount(time) : 0.0;
            return Transform.scale(
              scale: 1 + (0.055 * kick),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _MarkPainter(
                    image: _image,
                    t: time,
                    animate: widget.animate,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 0–1 white-hot peaks for the two end blinks.
double _flashAmount(double t) {
  if (t < 0.78 || t > 0.96) return 0;
  final u = (t - 0.78) / 0.18;
  if (u < 0.18) return _hump(u / 0.18);
  if (u < 0.36) return 0;
  if (u < 0.58) return _hump((u - 0.36) / 0.22);
  return 0;
}

/// 1 while the mark is shown, near 0 in the dark gap between blinks.
double _baseAmount(double t) {
  if (t < 0.78 || t > 0.96) return 1;
  final u = (t - 0.78) / 0.18;
  if (u >= 0.18 && u < 0.36) return 0.08;
  if (u >= 0.58 && u < 0.76) return 0.08;
  return 1;
}

double _hump(double u) {
  final s = math.sin(u.clamp(0.0, 1.0) * math.pi);
  return s * s;
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.image,
    required this.t,
    required this.animate,
  });

  final ui.Image? image;
  final double t;
  final bool animate;

  /// Bottom → top of each speed line, left leg then right leg.
  static const _legs = <(double, double, double, double)>[
    (0.098, 0.927, 0.259, 0.097),
    (0.148, 0.927, 0.272, 0.291),
    (0.199, 0.927, 0.293, 0.470),
    (0.665, 0.927, 0.742, 0.420),
    (0.716, 0.927, 0.842, 0.291),
    (0.768, 0.927, 0.938, 0.097),
  ];

  static const _circuit = <(double, double)>[
    (0.098, 0.930),
    (0.175, 0.520),
    (0.230, 0.260),
    (0.258, 0.090),
    (0.340, 0.280),
    (0.430, 0.480),
    (0.500, 0.650),
    (0.542, 0.571),
    (0.601, 0.505),
    (0.679, 0.416),
    (0.736, 0.350),
    (0.813, 0.261),
    (0.872, 0.194),
    (0.938, 0.090),
    (0.880, 0.280),
    (0.820, 0.520),
    (0.768, 0.930),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    if (image == null) return;

    final rect = Offset.zero & size;
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final base = animate ? _baseAmount(t) : 1.0;
    final flash = animate ? _flashAmount(t) : 0.0;

    if (animate) {
      final glow = 0.28 + (0.55 * flash);
      canvas.drawImageRect(
        image,
        src,
        rect,
        Paint()
          ..colorFilter = ColorFilter.mode(
            MomentumColors.accent.withValues(alpha: glow),
            BlendMode.srcIn,
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.045),
      );
    }

    canvas.drawImageRect(
      image,
      src,
      rect,
      Paint()
        ..colorFilter = ColorFilter.mode(
          Colors.white.withValues(alpha: base),
          BlendMode.modulate,
        ),
    );

    if (!animate) return;

    canvas.saveLayer(rect, Paint()..blendMode = BlendMode.plus);
    _paintLines(canvas, rect);
    _paintCircuit(canvas, rect);
    if (flash > 0) {
      canvas.drawRect(rect, Paint()..color = Colors.white.withValues(alpha: flash));
    }
    canvas.drawImageRect(
      image,
      src,
      rect,
      Paint()..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
  }

  void _paintLines(Canvas canvas, Rect rect) {
    for (var i = 0; i < _legs.length; i++) {
      final start = 0.04 + (i * 0.075);
      const dur = 0.12;
      final u = (t - start) / dur;
      if (u <= 0 || u >= 1) continue;
      final leg = _legs[i];
      final path = Path()
        ..moveTo(rect.left + leg.$1 * rect.width, rect.top + leg.$2 * rect.height)
        ..lineTo(rect.left + leg.$3 * rect.width, rect.top + leg.$4 * rect.height);
      final width = rect.width * 0.03;
      _comet(canvas, path, u, width);
      if (u > 0.62) {
        final blink = _hump((u - 0.62) / 0.38);
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(alpha: blink),
        );
      }
    }
  }

  void _paintCircuit(Canvas canvas, Rect rect) {
    const start = 0.52;
    const dur = 0.24;
    final u = (t - start) / dur;
    if (u <= 0 || u >= 1) return;
    final path = Path();
    for (var i = 0; i < _circuit.length; i++) {
      final point = _circuit[i];
      final offset = Offset(
        rect.left + point.$1 * rect.width,
        rect.top + point.$2 * rect.height,
      );
      if (i == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    _comet(canvas, path, Curves.easeInOut.transform(u.clamp(0.0, 1.0)), rect.width * 0.034, trail: 0.18);
  }

  void _comet(Canvas canvas, Path path, double u, double width, {double trail = 0.42}) {
    final metric = path.computeMetrics().first;
    final head = u.clamp(0.0, 1.0) * metric.length;
    final tail = math.max(0.0, head - metric.length * trail);
    final segment = metric.extractPath(tail, head);
    canvas.drawPath(
      segment,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 1.8
        ..strokeCap = StrokeCap.round
        ..color = MomentumColors.accent.withValues(alpha: 0.9),
    );
    canvas.drawPath(
      segment,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
    final tangent = metric.getTangentForOffset(head);
    if (tangent == null) return;
    canvas.drawCircle(
      tangent.position,
      width * 0.9,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) {
    return oldDelegate.t != t || oldDelegate.image != image || oldDelegate.animate != animate;
  }
}
