import 'package:shared_preferences/shared_preferences.dart';

class Settings {
  const Settings({this.fahrenheit = false, this.refreshEvery = 60});

  final bool fahrenheit;
  final int refreshEvery; // seconds, 0 = off

  Settings copyWith({bool? fahrenheit, int? refreshEvery}) => Settings(
    fahrenheit: fahrenheit ?? this.fahrenheit,
    refreshEvery: refreshEvery ?? this.refreshEvery,
  );
}

/// Small values → shared_preferences (not lists, not passwords).
class SettingsStore {
  final _prefs = SharedPreferencesAsync();

  /// A missing key gives null → default value via ??.
  Future<Settings> load() async => Settings(
    fahrenheit: await _prefs.getBool('fahrenheit') ?? false,
    refreshEvery: await _prefs.getInt('refresh_every') ?? 60,
  );

  Future<void> save(Settings s) async {
    await _prefs.setBool('fahrenheit', s.fahrenheit);
    await _prefs.setInt('refresh_every', s.refreshEvery);
  }
}
