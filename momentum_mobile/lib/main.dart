import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api/momentum_api.dart';
import 'settings/app_settings.dart';
import 'session.dart';
import 'screens/main_shell.dart';
import 'theme/momentum_theme.dart';
import 'ui/momentum_mark.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  runApp(const MomentumApp());
}

class MomentumApp extends StatefulWidget {
  const MomentumApp({super.key});

  @override
  State<MomentumApp> createState() => _MomentumAppState();
}

class _MomentumAppState extends State<MomentumApp> {
  final _session = Session();
  final _api = MomentumApi();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    await _session.load();
    _api.bearerToken = _session.token;
    final savedBase = await AppSettings.loadApiBase();
    if (savedBase != null) _api.setBaseUrl(savedBase);
    // Hold one pass of the mark so the line blink can finish.
    const minimum = Duration(milliseconds: 2700);
    final elapsed = DateTime.now().difference(started);
    if (elapsed < minimum) {
      await Future<void>.delayed(minimum - elapsed);
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Momentum',
      debugShowCheckedModeBanner: false,
      theme: momentumDarkTheme(),
      darkTheme: momentumDarkTheme(),
      themeMode: ThemeMode.dark,
      home: !_ready
          ? const Scaffold(body: MomentumLoading(markWidth: 240))
          : MainShell(api: _api, session: _session),
    );
  }
}
