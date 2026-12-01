import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_lab/app_database.dart';
import 'package:weather_lab/models.dart';
import 'package:weather_lab/sqlite_city_repository.dart';
import 'package:weather_lab/weather_cache.dart';

/// Real SQLite (through FFI) – the same code as in the app.
void main() {
  late Directory dir;
  late String path;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('weather_test');
    path = p.join(dir.path, 'weather.db');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  const presov = City(
    name: 'Prešov',
    region: 'Prešov Region, Slovakia',
    latitude: 49.0,
    longitude: 21.24,
  );

  final weather = CurrentWeather(
    time: DateTime.parse('2026-12-01T09:15'),
    temperature: 7.4,
    windSpeed: 11.2,
    code: 3,
  );

  test('new database contains the default cities in order', () async {
    final db = await openAppDatabase(path: path);
    final cities = await SqliteCityRepository(db).getAll();
    expect(
      [for (final c in cities) c.name],
      ['Trnava', 'Bratislava', 'Žilina', 'Košice'],
    );
    expect([for (final c in cities) c.id], [1, 2, 3, 4]);
    await db.close();
  });

  test(
    'add, remove and order survive closing the database ("restart")',
    () async {
      var db = await openAppDatabase(path: path);
      var repo = SqliteCityRepository(db);
      final added = await repo.add(presov);
      expect(added.id, 5);

      final all = await repo.getAll();
      await repo.remove(all.firstWhere((c) => c.name == 'Bratislava'));
      final rest = await repo.getAll();
      await repo.saveOrder(rest.reversed.toList());
      await db.close();

      db = await openAppDatabase(path: path); // onCreate does not run again
      repo = SqliteCityRepository(db);
      expect(
        [for (final c in await repo.getAll()) c.name],
        ['Prešov', 'Košice', 'Žilina', 'Trnava'],
      );
      await db.close();
    },
  );

  test('weather cache: JSON round trip, one row per city', () async {
    final db = await openAppDatabase(path: path);
    final cities = await SqliteCityRepository(db).getAll();
    final cache = SqliteWeatherCache(db);

    await cache.save(cities[0], weather);
    await cache.save(
      cities[0],
      CurrentWeather(time: weather.time, temperature: 3, windSpeed: 1, code: 0),
    );

    final all = await cache.loadAll();
    expect(all.keys, [cities[0].id]); // replace, not a second row
    expect(all[cities[0].id]!.weather.temperature, 3);
    expect(all[cities[0].id]!.weather.time, weather.time);
    await db.close();
  });

  test('removing a city removes its cache (ON DELETE CASCADE)', () async {
    final db = await openAppDatabase(path: path);
    final repo = SqliteCityRepository(db);
    final cache = SqliteWeatherCache(db);
    final trnava = (await repo.getAll()).first;

    await cache.save(trnava, weather);
    await repo.remove(trnava);

    expect(await cache.loadAll(), isEmpty);
    await db.close();
  });
}
