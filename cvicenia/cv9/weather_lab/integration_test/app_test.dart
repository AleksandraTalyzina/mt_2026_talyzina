// The real app on desktop: real SQLite file, real shared_preferences,
// real Open-Meteo. Rendered in phone size and saved as screenshots.
//   flutter test integration_test/app_test.dart -d windows
//     --dart-define=SHOT_DIR=<absolute path to screenshots>
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_lab/app_database.dart';
import 'package:weather_lab/cities_page.dart';
import 'package:weather_lab/main.dart';
import 'package:weather_lab/settings_store.dart';
import 'package:weather_lab/sqlite_city_repository.dart';
import 'package:weather_lab/weather_api.dart';
import 'package:weather_lab/weather_cache.dart';

const shotDir = String.fromEnvironment('SHOT_DIR', defaultValue: 'screenshots');
const phone = Size(400, 860);
final shotKey = GlobalKey();

/// Airplane mode – the desktop has none, so the HTTP client fails instead.
class SwitchableClient extends http.BaseClient {
  final _inner = http.Client();
  bool offline = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw http.ClientException('Airplane mode', request.url);
    return _inner.send(request);
  }
}

// real-time wait: pumps until [done] is true (at most 30 s)
Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  final start = DateTime.now();
  while (DateTime.now().difference(start) < const Duration(seconds: 30)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (done()) return;
  }
  fail('Timed out waiting');
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> takeShot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(shotKey),
  );
  final image = await boundary.toImage(pixelRatio: 2.5);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('$shotDir/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  debugPrint('[SHOT] ${file.path}');
}

List<String> visibleCities(WidgetTester tester) => [
  for (final tile in tester.widgetList<WeatherTile>(find.byType(WeatherTile)))
    tile.city.name,
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cv9 – cities, settings, restart, offline', (tester) async {
    await tester.binding.setSurfaceSize(phone);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dir = Directory.systemTemp.createTempSync('weather_it');
    final prefs = SharedPreferencesAsync();
    await prefs.clear();
    final client = SwitchableClient();
    final network = StreamController<bool>.broadcast();
    final store = SettingsStore();
    Database? db;

    /// Like main(): open the database, load settings, show CitiesPage.
    Future<void> launch(String dbName) async {
      await tester.pumpWidget(const SizedBox()); // "close the app"
      await db?.close();
      db = await openAppDatabase(path: p.join(dir.path, dbName));
      final settings = await store.load();
      await tester.pumpWidget(
        RepaintBoundary(
          key: shotKey,
          child: WeatherApp(
            home: CitiesPage(
              api: OpenMeteoApi(client: client),
              cities: SqliteCityRepository(db!),
              cache: SqliteWeatherCache(db!),
              settingsStore: store,
              initialSettings: settings,
              onlineChanges: network.stream,
            ),
          ),
        ),
      );
    }

    bool tilesHave(String unit, int count) =>
        find.textContaining(unit).evaluate().length == count;

    // 1. first start – default cities from the database, weather from API
    await launch('weather.db');
    await waitFor(tester, () => tilesHave('°C', 4));
    await settle(tester);
    expect(visibleCities(tester), ['Trnava', 'Bratislava', 'Žilina', 'Košice']);
    await takeShot(tester, '01_zoznam');

    // 2. detail
    await tester.tap(find.text('Trnava'));
    await waitFor(tester, () => find.text('Wind').evaluate().isNotEmpty);
    await settle(tester);
    await takeShot(tester, '02_detail');
    await tester.pageBack();
    await settle(tester);

    // 3. search → detail → Add to my cities
    await tester.tap(find.byTooltip('Search city'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Presov');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await waitFor(
      tester,
      () => find.text('Prešov Region, Slovakia').evaluate().isNotEmpty,
    );
    await settle(tester);
    await takeShot(tester, '03_hladanie');
    await tester.tap(find.text('Prešov').first);
    await waitFor(tester, () => find.text('Wind').evaluate().isNotEmpty);
    await tester.tap(find.text('Add to my cities'));
    await waitFor(tester, () => tilesHave('°C', 5));
    await settle(tester);
    expect(visibleCities(tester).last, 'Prešov');

    // 4. move Prešov to the top (desktop: drag handle)
    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle).last),
    );
    for (var i = 0; i < 30; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(tester);
    expect(visibleCities(tester).first, 'Prešov');
    await takeShot(tester, '04_presun');

    // 5. swipe Košice to the left – screenshot in the middle, then remove
    final swipe = await tester.startGesture(tester.getCenter(find.text('Košice')));
    for (var i = 0; i < 6; i++) {
      await swipe.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    await takeShot(tester, '05_odstranenie');
    await swipe.moveBy(const Offset(-250, 0));
    await swipe.up();
    await settle(tester);
    expect(visibleCities(tester), ['Prešov', 'Trnava', 'Bratislava', 'Žilina']);

    // 6. settings: °F + refresh every 30 s
    await tester.pump(const Duration(seconds: 4)); // let the SnackBar go
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('Fahrenheit'));
    await tester.tap(find.text('30 s'));
    await settle(tester);
    await takeShot(tester, '06_nastavenia');
    await tester.pageBack();
    await waitFor(tester, () => tilesHave('°F', 4));
    await settle(tester);

    // 7. restart – the same database file, settings from shared_preferences
    await launch('weather.db');
    await waitFor(tester, () => tilesHave('°F', 4));
    await settle(tester);
    expect(visibleCities(tester), ['Prešov', 'Trnava', 'Bratislava', 'Žilina']);
    expect(find.textContaining(RegExp(r'Next refresh in \d+ s')), findsOne);
    await takeShot(tester, '07_po_restarte');

    // 8. airplane mode → start the app → cached weather + strip with time
    client.offline = true;
    await launch('weather.db');
    await waitFor(
      tester,
      () => find.textContaining('Offline – data from').evaluate().isNotEmpty,
    );
    await settle(tester);
    expect(tilesHave('°F', 4), isTrue);
    await takeShot(tester, '08_offline_cache');

    // 9. network back → refresh by itself
    client.offline = false;
    network.add(true); // what connectivity_plus would send
    await waitFor(
      tester,
      () => find.textContaining('Offline').evaluate().isEmpty,
    );
    await settle(tester);
    await takeShot(tester, '09_siet_spat');

    // 10. offline and nothing in the cache (new database) → ErrorView
    client.offline = true;
    await launch('empty.db');
    await waitFor(tester, () => find.text('Retry').evaluate().isNotEmpty);
    await settle(tester);
    await takeShot(tester, '10_offline_bez_cache');

    await tester.pumpWidget(const SizedBox());
    await db?.close();
    await network.close();
    await prefs.clear();
    dir.deleteSync(recursive: true);
  });
}
