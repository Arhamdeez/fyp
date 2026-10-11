import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api/momentum_api.dart';
import '../config.dart';
import '../settings/app_settings.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.api});

  final MomentumApi api;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _server;
  String? _error;

  @override
  void initState() {
    super.initState();
    _server = TextEditingController(text: widget.api.baseUrl);
  }

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = normalizeApiBaseUrl(_server.text);
    if (!isApiBaseUrl(next)) {
      setState(() => _error = 'Use an address like http://192.168.1.20:5001');
      return;
    }
    await AppSettings.saveApiBase(next);
    widget.api.setBaseUrl(next);
    _server.text = next;
    if (!mounted) return;
    setState(() => _error = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Server saved')),
    );
  }

  Future<void> _reset() async {
    await AppSettings.clearApiBase();
    final fallback = momentumApiBaseUrl();
    widget.api.setBaseUrl(fallback);
    _server.text = fallback;
    if (!mounted) return;
    setState(() => _error = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Using the built-in address')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        children: [
          FadeUp(
            child: Text(
              'The phone, the scanner, and the computer.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: MomentumColors.muted,
                  ),
            ),
          ),
          const SizedBox(height: 22),
          const FadeUp(
            delay: Duration(milliseconds: 40),
            child: SectionLabel('Server'),
          ),
          const SizedBox(height: 10),
          FadeUp(
            delay: const Duration(milliseconds: 70),
            child: AppPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Same Wi-Fi as the computer. The scanner does not use this.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _server,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Computer address',
                      hintText: 'http://192.168.1.20:5001',
                    ),
                    onSubmitted: (_) => _save(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(color: MomentumColors.bad, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: _save,
                        child: const Text('Save'),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: _reset,
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          const FadeUp(
            delay: Duration(milliseconds: 100),
            child: SectionLabel('Phone'),
          ),
          const SizedBox(height: 10),
          FadeUp(
            delay: const Duration(milliseconds: 130),
            child: AppPanel(
              onTap: openAppSettings,
              child: const _NeedRow(
                icon: Icons.bluetooth,
                title: 'Bluetooth',
                detail: 'Pair the scanner, then connect it on Live.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          FadeUp(
            delay: const Duration(milliseconds: 160),
            child: AppPanel(
              onTap: openAppSettings,
              child: const _NeedRow(
                icon: Icons.location_on_outlined,
                title: 'Location',
                detail: 'Used for routes and the weather along them.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: MomentumColors.raised,
            border: Border.all(color: MomentumColors.hairline),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 20, color: MomentumColors.paper),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(detail, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const Icon(Icons.chevron_right, color: MomentumColors.muted),
      ],
    );
  }
}
