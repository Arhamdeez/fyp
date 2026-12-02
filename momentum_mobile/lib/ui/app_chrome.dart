import 'package:flutter/material.dart';

import '../theme/momentum_theme.dart';

class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.message, this.title});

  final String message;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Info',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: const Icon(Icons.info_outline, size: 18, color: MomentumColors.muted),
      onPressed: () {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: title == null ? null : Text(title!),
            content: Text(message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        );
      },
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: MomentumColors.muted,
            letterSpacing: 1.6,
          ),
    );
  }
}

class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.onLongPress,
    this.accent,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: MomentumColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent?.withValues(alpha: 0.45) ?? MomentumColors.hairline,
        ),
      ),
      child: child,
    );
    if (onTap == null && onLongPress == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: body,
      ),
    );
  }
}

class LiveDot extends StatefulWidget {
  const LiveDot({super.key, required this.live, this.size = 8});

  final bool live;
  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.live) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(LiveDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.live && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.live) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.live ? MomentumColors.good : MomentumColors.muted;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final pulse = widget.live ? 0.45 + (_c.value * 0.55) : 1.0;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: pulse),
            boxShadow: widget.live
                ? [
                    BoxShadow(
                      color: MomentumColors.good.withValues(alpha: 0.35 * _c.value),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
        );
      },
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.live,
    required this.label,
  });

  final bool live;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: live ? const Color(0xFF152018) : MomentumColors.raised,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: live
              ? MomentumColors.good.withValues(alpha: 0.4)
              : MomentumColors.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiveDot(live: live, size: 7),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: live ? MomentumColors.good : MomentumColors.muted,
                  letterSpacing: 0.8,
                ),
          ),
        ],
      ),
    );
  }
}

class MetricReadout extends StatelessWidget {
  const MetricReadout({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.compact = false,
  });

  final String label;
  final String value;
  final String? unit;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(label),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 6 * (1 - t)),
              child: child,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact ? theme.textTheme.headlineSmall : theme.textTheme.headlineMedium)
                      ?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 6),
                Text(
                  unit!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: MomentumColors.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Compass needle that tracks fused heading. 0° is north, up the screen.
class HeadingReadout extends StatefulWidget {
  const HeadingReadout({
    super.key,
    required this.headingDeg,
    this.cardinal = '',
  });

  final double? headingDeg;
  final String cardinal;

  @override
  State<HeadingReadout> createState() => _HeadingReadoutState();
}

class _HeadingReadoutState extends State<HeadingReadout> {
  double _turns = 0;

  @override
  void initState() {
    super.initState();
    _nudgeTurns(widget.headingDeg);
  }

  @override
  void didUpdateWidget(HeadingReadout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.headingDeg != widget.headingDeg) {
      _nudgeTurns(widget.headingDeg);
    }
  }

  void _nudgeTurns(double? deg) {
    if (deg == null) return;
    final target = (deg % 360) / 360;
    var current = _turns % 1;
    if (current < 0) current += 1;
    var delta = target - current;
    if (delta > 0.5) delta -= 1;
    if (delta < -0.5) delta += 1;
    _turns += delta;
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.headingDeg != null;
    final cardinal = widget.cardinal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Heading'),
        const SizedBox(height: 6),
        Row(
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 240),
              opacity: ready ? 1 : 0.35,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MomentumColors.raised,
                  border: Border.all(color: MomentumColors.hairline),
                ),
                alignment: Alignment.center,
                child: AnimatedRotation(
                  turns: _turns,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.navigation_rounded,
                    size: 22,
                    color: ready ? MomentumColors.accent : MomentumColors.muted,
                  ),
                ),
              ),
            ),
            if (cardinal.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                cardinal,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: MomentumColors.muted,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class ThinBar extends StatelessWidget {
  const ThinBar({super.key, required this.value, this.color});

  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: 3,
        backgroundColor: MomentumColors.hairline,
        color: color ?? MomentumColors.accent,
      ),
    );
  }
}

/// Same pull-to-refresh on every scroll page.
class AppRefresh extends StatelessWidget {
  const AppRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  static const scrollPhysics = AlwaysScrollableScrollPhysics();

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: MomentumColors.accent,
      backgroundColor: MomentumColors.raised,
      displacement: 52,
      strokeWidth: 2.2,
      triggerMode: RefreshIndicatorTriggerMode.onEdge,
      onRefresh: onRefresh,
      child: child,
    );
  }
}

class FadeUp extends StatelessWidget {
  const FadeUp({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay.inMilliseconds.clamp(0, 280)),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
