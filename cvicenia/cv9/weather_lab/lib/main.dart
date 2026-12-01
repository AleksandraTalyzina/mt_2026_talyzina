import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_database.dart';
import 'cities_page.dart';
import 'city_repository.dart';
import 'settings_store.dart';
import 'sqlite_city_repository.dart';
import 'weather_api.dart';
import 'weather_cache.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // plugins before runApp

  // sqflite has no Windows/Linux plugin – use SQLite through FFI there
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final settingsStore = SettingsStore();
  final settings = await settingsStore.load();

  // one line decides where the data live
  final db = await openAppDatabase();
  final CityRepository cities = SqliteCityRepository(db);
  // final CityRepository cities = InMemoryCityRepository(defaultCities);
  debugPrint('Database: ${db.path}');

  runApp(
    WeatherApp(
      home: CitiesPage(
        api: OpenMeteoApi(), // one client for the whole app
        cities: cities,
        cache: SqliteWeatherCache(db),
        settingsStore: settingsStore,
        initialSettings: settings,
        // connectivity_plus knows only the connection type – Wi-Fi does not
        // mean internet; the main signal is still a failed request
        onlineChanges: Connectivity().onConnectivityChanged.map(
          (results) => results.any((r) => r != ConnectivityResult.none),
        ),
      ),
    ),
  );
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weather',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: home,
    );
  }
}
