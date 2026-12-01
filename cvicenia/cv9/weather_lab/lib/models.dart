/// A place on the map. [id] comes from the database – null until saved.
class City {
  const City({
    this.id,
    required this.name,
    required this.region,
    required this.latitude,
    required this.longitude,
  });

  final int? id;
  final String name;
  final String region; // e.g. "Trnava Region, Slovakia"
  final double latitude;
  final double longitude;

  City copyWith({int? id}) => City(
    id: id ?? this.id,
    name: name,
    region: region,
    latitude: latitude,
    longitude: longitude,
  );

  /// One item of the geocoding API response ("results": [...]).
  factory City.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'name': String name,
        'latitude': num latitude,
        'longitude': num longitude,
      } =>
        City(
          name: name,
          // admin1 (region) or country may be missing
          region: [
            json['admin1'],
            json['country'],
          ].whereType<String>().join(', '),
          latitude: latitude.toDouble(),
          longitude: longitude.toDouble(),
        ),
      _ => throw const FormatException('Unexpected city JSON'),
    };
  }

  /// A row of the `cities` table → City (like fromJson, but for SQLite).
  factory City.fromMap(Map<String, Object?> row) => City(
    id: row['id'] as int,
    name: row['name'] as String,
    region: row['region'] as String,
    latitude: (row['latitude'] as num).toDouble(),
    longitude: (row['longitude'] as num).toDouble(),
  );

  /// City → row of the `cities` table. Without id (the database assigns it)
  /// and without position (the repository manages the order).
  Map<String, Object?> toMap() => {
    'name': name,
    'region': region,
    'latitude': latitude,
    'longitude': longitude,
  };

  /// The geocoding API can return the same place with slightly different
  /// coordinates – ~1 km is close enough.
  bool isSamePlace(City other) =>
      (latitude - other.latitude).abs() < 0.01 &&
      (longitude - other.longitude).abs() < 0.01;
}

/// Inserted into the database when it is created for the first time.
const defaultCities = [
  City(
    name: 'Trnava',
    region: 'Trnava Region, Slovakia',
    latitude: 48.38,
    longitude: 17.59,
  ),
  City(
    name: 'Bratislava',
    region: 'Bratislava Region, Slovakia',
    latitude: 48.15,
    longitude: 17.11,
  ),
  City(
    name: 'Žilina',
    region: 'Žilina Region, Slovakia',
    latitude: 49.22,
    longitude: 18.74,
  ),
  City(
    name: 'Košice',
    region: 'Košice Region, Slovakia',
    latitude: 48.72,
    longitude: 21.26,
  ),
];

class CurrentWeather {
  const CurrentWeather({
    required this.time,
    required this.temperature,
    required this.windSpeed,
    required this.code,
  });

  final DateTime time; // UTC time of the measurement (from the API)
  final double temperature; // always °C – °F only when displayed
  final double windSpeed; // km/h
  final int code; // WMO weather code

  factory CurrentWeather.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'current': {
          'time': String time,
          'temperature_2m': num temperature,
          'wind_speed_10m': num wind,
          'weather_code': int code,
        },
      } =>
        CurrentWeather(
          time: DateTime.parse(time),
          temperature: temperature.toDouble(),
          windSpeed: wind.toDouble(),
          code: code,
        ),
      _ => throw const FormatException('Unexpected weather JSON'),
    };
  }

  /// Same shape as the API response → the cache can be read back
  /// with the existing [CurrentWeather.fromJson].
  Map<String, dynamic> toJson() => {
    'current': {
      'time': time.toIso8601String(),
      'temperature_2m': temperature,
      'wind_speed_10m': windSpeed,
      'weather_code': code,
    },
  };
}

/// Weather from the cache + when it was downloaded.
class CachedWeather {
  const CachedWeather({required this.weather, required this.fetchedAt});

  final CurrentWeather weather;
  final DateTime fetchedAt;
}
