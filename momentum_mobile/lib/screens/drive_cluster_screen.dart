import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../live/obd_live_store.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';

/// Full-screen cluster for a phone mounted sideways in the car.
class DriveClusterScreen extends StatefulWidget {
  const DriveClusterScreen({super.key});

  @override
  State<DriveClusterScreen> createState() => _DriveClusterScreenState();
}

class _DriveClusterScreenState extends State<DriveClusterScreen> {
  var _open = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _keepScreenOn();
  }

  Future<void> _keepScreenOn() async {
    try {
      await WakelockPlus.enable();
    } on Object catch (e) {
      debugPrint('Could not keep the screen on: $e');
    }
    if (!_open) {
      try {
        await WakelockPlus.disable();
      } on Object catch (e) {
        debugPrint('Could not restore screen timeout: $e');
      }
    }
  }

  @override
  void dispose() {
    _open = false;
    unawaited(WakelockPlus.disable());
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MomentumColors.ink,
      body: ListenableBuilder(
        listenable: ObdLiveStore.instance,
        builder: (context, _) {
          final live = ObdLiveStore.instance;
          final connected = live.elmConnected;
          final notice = connected && live.notices.isNotEmpty ? live.notices.first : null;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 6, 28, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(connected: connected, notice: notice),
                  const SizedBox(height: 6),
                  _RpmBar(rpm: connected ? live.rpm : null),
                  Expanded(child: _SpeedBlock(speed: connected ? live.speedKph : null)),
                  _ReadoutRail(
                    throttle: connected ? live.throttlePct : null,
                    fuel: connected ? live.fuelLevelPct : null,
                    coolant: connected ? live.coolantTempC : null,
                    load: connected ? live.engineLoadPct : null,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

const _label = TextStyle(
  color: MomentumColors.muted,
  fontSize: 11,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.2,
);

class _Header extends StatelessWidget {
  const _Header({required this.connected, required this.notice});

  final bool connected;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final noticeColor = _noticeColor(notice);
    return Row(
      children: [
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: MomentumColors.paper,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const Size(36, 36),
            fixedSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.close, size: 20),
        ),
        const SizedBox(width: 4),
        LiveDot(live: connected, size: 6),
        const SizedBox(width: 8),
        Text(
          connected ? 'Live' : 'Scanner off',
          style: _label.copyWith(color: connected ? MomentumColors.good : MomentumColors.muted),
        ),
        const Spacer(),
        if (notice != null)
          Flexible(
            child: Text(
              notice!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: noticeColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }

  Color _noticeColor(String? notice) {
    final text = notice?.toLowerCase() ?? '';
    if (text.contains('check engine') || text.contains('hot')) return MomentumColors.bad;
    return MomentumColors.warn;
  }
}

class _RpmBar extends StatefulWidget {
  const _RpmBar({required this.rpm});

  final double? rpm;

  @override
  State<_RpmBar> createState() => _RpmBarState();
}

class _RpmBarState extends State<_RpmBar> with SingleTickerProviderStateMixin {
  static const _maxRpm = 8000.0;

  late final AnimationController _motion;
  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
    _to = _fraction(widget.rpm);
    _from = _to;
    _motion.value = 1;
  }

  @override
  void didUpdateWidget(_RpmBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _fraction(widget.rpm);
    if (next == _to) return;
    _from = _position;
    _to = next;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  double _fraction(double? rpm) => ((rpm ?? 0) / _maxRpm).clamp(0.0, 1.0);

  double get _position {
    final t = Curves.easeOutCubic.transform(_motion.value);
    return _from + (_to - _from) * t;
  }

  @override
  Widget build(BuildContext context) {
    final hot = (widget.rpm ?? 0) >= 6500;
    final label = widget.rpm == null ? '—' : widget.rpm!.round().toString();
    final fill = hot ? MomentumColors.bad : MomentumColors.paper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Rpm', style: _label),
            const Spacer(),
            Text(
              label,
              style: TextStyle(
                fontSize: 44,
                height: 1,
                fontWeight: FontWeight.w500,
                letterSpacing: -1.2,
                color: hot ? MomentumColors.bad : MomentumColors.paper,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 4,
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final x = width * _position;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: MomentumColors.raised,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Positioned(
                        left: width * 0.8,
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: MomentumColors.bad.withValues(alpha: 0.28),
                            borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        width: x.clamp(0, width),
                        top: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _Tick('0'),
            _Tick('2'),
            _Tick('4'),
            _Tick('6'),
            _Tick('8', hot: true),
          ],
        ),
      ],
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick(this.label, {this.hot = false});

  final String label;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: hot ? MomentumColors.bad : MomentumColors.muted,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _SpeedBlock extends StatelessWidget {
  const _SpeedBlock({required this.speed});

  final int? speed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              speed?.toString() ?? '—',
              style: const TextStyle(
                fontSize: 160,
                height: 0.85,
                fontWeight: FontWeight.w500,
                letterSpacing: -4,
                color: MomentumColors.paper,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        const Text('km/h', style: _label),
      ],
    );
  }
}

class _ReadoutRail extends StatelessWidget {
  const _ReadoutRail({
    required this.throttle,
    required this.fuel,
    required this.coolant,
    required this.load,
  });

  final double? throttle;
  final double? fuel;
  final double? coolant;
  final double? load;

  @override
  Widget build(BuildContext context) {
    final throttleHot = throttle != null && throttle! >= 70;
    final fuelLow = fuel != null && fuel! <= 15;
    final fuelEmpty = fuel != null && fuel! <= 8;
    final hot = coolant != null && coolant! >= 105;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: MomentumColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Mini(
                label: 'Throttle',
                value: throttle == null ? '—' : '${throttle!.round()}%',
                fraction: throttle == null ? null : (throttle! / 100).clamp(0.0, 1.0),
                color: throttleHot ? MomentumColors.bad : MomentumColors.paper,
              ),
            ),
            const _Rule(),
            Expanded(
              child: _Mini(
                label: 'Fuel',
                value: fuel == null ? '—' : '${fuel!.round()}%',
                fraction: fuel == null ? null : (fuel! / 100).clamp(0.0, 1.0),
                color: fuelEmpty
                    ? MomentumColors.bad
                    : fuelLow
                        ? MomentumColors.warn
                        : MomentumColors.paper,
              ),
            ),
            const _Rule(),
            Expanded(
              child: _Mini(
                label: 'Coolant',
                value: coolant == null ? '—' : '${coolant!.round()}°',
                color: hot ? MomentumColors.bad : MomentumColors.paper,
              ),
            ),
            const _Rule(),
            Expanded(
              child: _Mini(
                label: 'Load',
                value: load == null ? '—' : '${load!.round()}%',
                color: MomentumColors.paper,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 1,
      height: 36,
      child: ColoredBox(color: MomentumColors.hairline),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({
    required this.label,
    required this.value,
    required this.color,
    this.fraction,
  });

  final String label;
  final String value;
  final Color color;
  final double? fraction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _label, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              height: 1.1,
              fontWeight: FontWeight.w500,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (fraction != null) ...[
            const SizedBox(height: 8),
            _ThinBar(fraction: fraction!, color: color),
          ],
        ],
      ),
    );
  }
}

class _ThinBar extends StatelessWidget {
  const _ThinBar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(1),
      child: SizedBox(
        height: 2,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: fraction.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) {
            return Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: MomentumColors.raised),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: value,
                    heightFactor: 1,
                    child: ColoredBox(color: color),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
