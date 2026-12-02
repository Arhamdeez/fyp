import 'package:flutter/material.dart';

import '../api/momentum_api.dart';
import '../live/obd_live_store.dart';
import '../session.dart';
import '../theme/momentum_theme.dart';
import '../motion/app_motion.dart';
import 'settings_screen.dart';
import '../ui/app_chrome.dart';
import '../ui/momentum_mark.dart';
import 'tabs/analysis_tab.dart';
import 'tabs/dashboard_tab.dart';
import 'tabs/obd_tab.dart';
import 'tabs/routes_tab.dart';
import 'tabs/vehicle_tab.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.api, required this.session});

  final MomentumApi api;
  final Session session;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  /// Built on first visit so hidden tabs do not start network, GPS, or Bluetooth work.
  /// Live is created up front so the OBD adapter can connect when the app opens.
  final List<Widget?> _pages = List<Widget?>.filled(5, null);

  @override
  void initState() {
    super.initState();
    _pages[2] = const ObdTab();
  }

  Widget _page(int i) {
    final cached = _pages[i];
    if (cached != null) return cached;
    if (i != _index) return const SizedBox.shrink();
    final page = switch (i) {
      0 => DashboardTab(
          api: widget.api,
          onNavigateToTab: (next) => setState(() => _index = next),
        ),
      1 => VehicleTab(api: widget.api),
      2 => const ObdTab(),
      3 => const AnalysisTab(),
      4 => RoutesTab(api: widget.api),
      _ => const SizedBox.shrink(),
    };
    _pages[i] = page;
    return page;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ObdLiveStore.instance,
      builder: (context, _) {
        final obd = ObdLiveStore.instance;
        final obdLive = obd.elmConnected;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 20,
            title: const Row(
              children: [
                MomentumMark(width: 34),
                SizedBox(width: 10),
                Text(
                  'MOMENTUM',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3.4,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: StatusPill(
                  live: obdLive,
                  label: obdLive ? 'LIVE' : 'STANDBY',
                ),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () {
                  Navigator.of(context).push<void>(
                    fadeSlidePageRoute(SettingsScreen(api: widget.api)),
                  );
                },
                icon: const Icon(Icons.settings_outlined, color: MomentumColors.muted),
              ),
            ],
          ),
          body: IndexedStack(
            index: _index,
            children: [for (var i = 0; i < _pages.length; i++) _page(i)],
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: MomentumColors.hairline),
              ),
            ),
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard),
                  label: 'Home',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.garage_outlined),
                  selectedIcon: Icon(Icons.garage),
                  label: 'Garage',
                ),
                NavigationDestination(
                  icon: Icon(obdLive ? Icons.sensors : Icons.sensors_outlined),
                  selectedIcon: const Icon(Icons.sensors),
                  label: 'Live',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.ssid_chart_outlined),
                  selectedIcon: Icon(Icons.ssid_chart),
                  label: 'Drive',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.alt_route_outlined),
                  selectedIcon: Icon(Icons.alt_route),
                  label: 'Go',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
