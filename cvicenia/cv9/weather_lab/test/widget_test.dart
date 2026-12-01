import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:weather_lab/cities_page.dart';
import 'package:weather_lab/city_repository.dart';
import 'package:weather_lab/models.dart';
import 'package:weather_lab/settings_store.dart';
import 'package:weather_lab/weather_api.dart';
import 'package:weather_lab/weather_cache.dart';

/// Open-Meteo without internet: every city gets [temperature].
class FakeServer {
  bool online = true;
  double temperature = 7.4;

  late final api = OpenMeteoApi(
    client: MockClient((request) async {
      if (!online) throw http.ClientException('offline', request.url);
      final body = request.url.host.startsWith('geocoding')
          ? {
              'results': [
                {
                  'name': 'Prešov',
                  'latitude': 48.99923,
                  'longitude': 21.2355,
                  'admin1': 'Prešov Region',
                  'country': 'Slovakia',
                },
              ],
            }
          : {
              'current': {
                'time': '2026-12-01T09:15',
                'temperature_2m': temperature,
                'wind_speed_10m': 11.2,
                'weather_code': 3,
              },
            };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
}

void main() {
  late FakeServer server;
  late InMemoryCityRepository cities;
  late StreamController<bool> network;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    server = FakeServer();
    cities = InMemoryCityRepository(defaultCities); // ids 1..4
    network = StreamController<bool>.broadcast();
  });

  tearDown(() => network.close());

  Widget app({
    WeatherCache? cache,
    Settings settings = const Settings(refreshEvery: 0),
  }) => MaterialApp(
    home: CitiesPage(
      api: server.api,
      cities: cities,
      cache: cache ?? InMemoryWeatherCache(),
      settingsStore: SettingsStore(),
      initialSettings: settings,
      onlineChanges: network.stream,
    ),
  );

  CachedWeather cached(double temperature, DateTime fetchedAt) => CachedWeather(
    weather: CurrentWeather(
      time: DateTime.utc(2026, 12, 1, 9),
      temperature: temperature,
      windSpeed: 5,
      code: 0,
    ),
    fetchedAt: fetchedAt,
  );

  testWidgets('shows my cities with weather from the server', (tester) async {
    await tester.pumpWidget(app(settings: const Settings()));
    await tester.pumpAndSettle();

    for (final name in ['Trnava', 'Bratislava', 'Žilina', 'Košice']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('7 °C'), findsNWidgets(4));
    expect(find.text('Overcast · wind 11 km/h'), findsNWidgets(4));
    expect(find.textContaining('Next refresh in'), findsOneWidget);
  });

  testWidgets('successful refresh is saved to the cache', (tester) async {
    final cache = InMemoryWeatherCache();
    await tester.pumpWidget(app(cache: cache));
    await tester.pumpAndSettle();

    final saved = await cache.loadAll();
    expect(saved.keys, unorderedEquals([1, 2, 3, 4]));
    expect(saved[1]!.weather.temperature, 7.4);
  });

  testWidgets('offline: cached weather + strip, network back → refresh', (
    tester,
  ) async {
    server.online = false;
    final cache = InMemoryWeatherCache({
      for (final id in [1, 2, 3, 4])
        id: cached(5, DateTime(2026, 12, 1, 14, 32)),
    });
    await tester.pumpWidget(app(cache: cache));
    await tester.pumpAndSettle();

    expect(find.textContaining('Offline – data from'), findsOneWidget);
    expect(find.text('No internet connection'), findsOneWidget);
    expect(find.text('5 °C'), findsNWidgets(4));

    server
      ..online = true
      ..temperature = 9;
    network.add(true); // connectivity_plus: network is back
    await tester.pumpAndSettle();

    expect(find.textContaining('Offline'), findsNothing);
    expect(find.text('9 °C'), findsNWidgets(4));
  });

  testWidgets('offline without cache → ErrorView with Retry', (tester) async {
    server.online = false;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('No internet connection'), findsOneWidget);
    expect(find.text('Trnava'), findsNothing);

    server.online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Trnava'), findsOneWidget);
    expect(find.text('7 °C'), findsNWidgets(4));
  });

  testWidgets('°F only when displayed', (tester) async {
    server.temperature = 10;
    await tester.pumpWidget(
      app(settings: const Settings(fahrenheit: true, refreshEvery: 0)),
    );
    await tester.pumpAndSettle();

    expect(find.text('50 °F'), findsNWidgets(4));
  });

  testWidgets('swipe left removes the city from the repository', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.drag(find.text('Bratislava'), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(find.text('Bratislava'), findsNothing);
    expect(find.text('Bratislava removed'), findsOneWidget); // SnackBar
    final names = [for (final c in await cities.getAll()) c.name];
    expect(names, ['Trnava', 'Žilina', 'Košice']);
  });

  testWidgets('search → detail → Add to my cities → saved at the end', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search city'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Presov');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Prešov'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to my cities'));
    await tester.pumpAndSettle();

    expect(find.text('Prešov'), findsOneWidget);
    final all = await cities.getAll();
    expect(all.last.name, 'Prešov');
    expect(all.last.id, 5);
    expect(find.text('7 °C'), findsNWidgets(5));
  });

  testWidgets('settings are returned from SettingsPage and saved', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fahrenheit'));
    await tester.tap(find.text('5 min'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('45 °F'), findsNWidgets(4)); // 7.4 °C
    // countdown restarted from 300 s (it may have ticked during the transition)
    expect(
      find.textContaining(RegExp(r'^Next refresh in (300|29\d) s$')),
      findsOneWidget,
    );

    final saved = await SettingsStore().load(); // "after restart"
    expect(saved.fahrenheit, isTrue);
    expect(saved.refreshEvery, 300);
  });
}
