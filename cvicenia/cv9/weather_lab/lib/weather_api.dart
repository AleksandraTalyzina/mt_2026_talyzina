import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The only class that knows the URLs and the JSON format of Open-Meteo.
/// Screens call [currentWeather] and [searchCities].
class OpenMeteoApi {
  OpenMeteoApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  int requestCount = 0;

  Future<CurrentWeather> currentWeather(City city) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '${city.latitude}',
      'longitude': '${city.longitude}',
      'current': 'temperature_2m,wind_speed_10m,weather_code',
    });
    final json = await _getJson(uri);
    return _parse(() => CurrentWeather.fromJson(json));
  }

  Future<List<City>> searchCities(String name) async {
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': name,
      'count': '10',
    });
    final json = await _getJson(uri);
    // no "results" key when nothing is found
    final results = json['results'];
    if (results is! List) return const [];
    return _parse(
      () => [
        for (final item in results)
          if (item is Map<String, dynamic>) City.fromJson(item),
      ],
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    requestCount++;
    debugPrint('GET #$requestCount $uri');
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const ApiException('Server is not responding');
    } on http.ClientException {
      throw const ApiException('No internet connection');
    }
    if (response.statusCode != 200) {
      throw ApiException('Server error (${response.statusCode})');
    }
    return _parse(
      () => switch (jsonDecode(response.body)) {
        Map<String, dynamic> json => json,
        _ => throw const FormatException('JSON object expected'),
      },
    );
  }

  /// Unexpected JSON is also an API error – screens handle only ApiException.
  T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw const ApiException('Unexpected response from server');
    }
  }
}
