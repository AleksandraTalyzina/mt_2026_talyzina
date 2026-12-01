import 'package:flutter/material.dart';

import 'settings_store.dart';

/// Edits a copy of the settings and returns it via Navigator.pop
/// when the user leaves. CitiesPage saves it.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.settings});

  final Settings settings;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Settings _settings = widget.settings;

  @override
  Widget build(BuildContext context) {
    // back arrow and system back both return the edited copy
    return PopScope<Settings>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _settings);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(
          children: [
            SwitchListTile(
              title: const Text('Fahrenheit'),
              subtitle: Text(_settings.fahrenheit ? '°F' : '°C'),
              value: _settings.fahrenheit,
              onChanged: (v) =>
                  setState(() => _settings = _settings.copyWith(fahrenheit: v)),
            ),
            const ListTile(title: Text('Automatic refresh')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Off')),
                  ButtonSegment(value: 30, label: Text('30 s')),
                  ButtonSegment(value: 60, label: Text('1 min')),
                  ButtonSegment(value: 300, label: Text('5 min')),
                ],
                selected: {_settings.refreshEvery},
                onSelectionChanged: (s) => setState(
                  () => _settings = _settings.copyWith(refreshEvery: s.first),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
