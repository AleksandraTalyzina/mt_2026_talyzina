import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// The last downloaded weather of each city.
abstract interface class WeatherCache {
  Future<void> save(City city, CurrentWeather weather);
  Future<Map<int, CachedWeather>> loadAll(); // key = city id
}

class SqliteWeatherCache implements WeatherCache {
  SqliteWeatherCache(this._db);

  final Database _db;

  // replace – one row per city, a new one overwrites it
  @override
  Future<void> save(City city, CurrentWeather weather) =>
      _db.insert('weather_cache', {
        'city_id': city.id,
        'json': jsonEncode(weather.toJson()),
        'fetched_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<Map<int, CachedWeather>> loadAll() async {
    final rows = await _db.query('weather_cache');
    return {
      for (final row in rows)
        row['city_id'] as int: CachedWeather(
          weather: CurrentWeather.fromJson(
            jsonDecode(row['json'] as String) as Map<String, dynamic>,
          ),
          fetchedAt: DateTime.fromMillisecondsSinceEpoch(
            row['fetched_at'] as int,
          ),
        ),
    };
  }
}

/// For tests – lost after a restart.
class InMemoryWeatherCache implements WeatherCache {
  InMemoryWeatherCache([Map<int, CachedWeather>? initial])
    : _items = {...?initial};

  final Map<int, CachedWeather> _items;

  @override
  Future<void> save(City city, CurrentWeather weather) async {
    _items[city.id!] = CachedWeather(
      weather: weather,
      fetchedAt: DateTime.now(),
    );
  }

  @override
  Future<Map<int, CachedWeather>> loadAll() async => Map.of(_items);
}
