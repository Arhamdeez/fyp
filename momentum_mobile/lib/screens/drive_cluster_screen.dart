import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../live/obd_live_store.dart';
import '../theme/momentum_theme.dart';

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
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 28),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        connected ? 'LIVE' : 'CONNECT THE SCANNER',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              letterSpacing: 1.6,
                              color: connected ? MomentumColors.good : MomentumColors.muted,
                            ),
                      ),
                      const Spacer(),
                      if (connected && live.notices.isNotEmpty)
                        Flexible(
                          child: Text(
                            live.notices.first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: MomentumColors.bad,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _RpmBar(rpm: connected ? live.rpm : null),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 5,
                          child: _SpeedBlock(speed: connected ? live.speedKph : null),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 3,
                          child: _ThrottlePedal(percent: connected ? live.throttlePct : null),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 4,
                          child: _SideReadouts(
                            coolant: connected ? live.coolantTempC : null,
                            load: connected ? live.engineLoadPct : null,
                          ),
                        ),
                      ],
                    ),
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
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text(
              'RPM',
              style: TextStyle(
                color: MomentumColors.muted,
                letterSpacing: 1.8,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              label,
              style: TextStyle(
                fontSize: 28,
                height: 1,
                fontWeight: FontWeight.w600,
                color: hot ? MomentumColors.bad : MomentumColors.paper,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 22,
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              final t = _position;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final x = width * t;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: MomentumColors.raised,
                            borderRadius: BorderRadius.circular(6),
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
                            color: MomentumColors.bad.withValues(alpha: 0.22),
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(6),
                            ),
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
                            color: hot ? MomentumColors.bad : MomentumColors.accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (x - 1.5).clamp(0.0, width - 3),
                        top: -3,
                        bottom: -3,
                        width: 3,
                        child: const ColoredBox(color: MomentumColors.paper),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SpeedBlock extends StatelessWidget {
  const _SpeedBlock({required this.speed});

  final int? speed;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SPEED',
          style: TextStyle(
            color: MomentumColors.muted,
            letterSpacing: 1.8,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              speed?.toString() ?? '—',
              style: const TextStyle(
                fontSize: 180,
                height: 0.9,
                fontWeight: FontWeight.w600,
                color: MomentumColors.paper,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const Text(
          'km/h',
          style: TextStyle(color: MomentumColors.muted, fontSize: 22),
        ),
      ],
    );
  }
}

class _ThrottlePedal extends StatelessWidget {
  const _ThrottlePedal({required this.percent});

  final double? percent;

  @override
  Widget build(BuildContext context) {
    final t = ((percent ?? 0) / 100).clamp(0.0, 1.0);
    final hot = t >= 0.7;
    final fill = hot ? MomentumColors.bad : MomentumColors.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'THROTTLE',
          style: TextStyle(
            color: MomentumColors.muted,
            letterSpacing: 1.8,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          percent == null ? '—' : '${percent!.round()}%',
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w600,
            color: hot ? MomentumColors.bad : MomentumColors.paper,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 84,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: MomentumColors.raised,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: MomentumColors.hairline),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(27),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: percent == null ? 0 : (t == 0 ? 0.04 : t),
                      widthFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: percent == null ? MomentumColors.hairline : fill,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SideReadouts extends StatelessWidget {
  const _SideReadouts({
    required this.coolant,
    required this.load,
  });

  final double? coolant;
  final double? load;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _mini(
          'COOLANT',
          coolant == null ? '—' : '${coolant!.round()}°',
          coolant != null && coolant! >= 105,
        ),
        const SizedBox(height: 18),
        _mini('LOAD', load == null ? '—' : '${load!.round()}%', false),
      ],
    );
  }

  Widget _mini(String label, String value, bool warn) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: MomentumColors.muted,
            letterSpacing: 1.4,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w600,
            color: warn ? MomentumColors.bad : MomentumColors.paper,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
