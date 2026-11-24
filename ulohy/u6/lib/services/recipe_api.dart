import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/recipe.dart';
import 'search_log.dart';

enum RecipeSort { defaultOrder, rating, prepTime, name }

class RecipeApiException implements Exception {
  const RecipeApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The only class that knows the URL and the JSON format.
class RecipeApi {
  static const bool simulateError = bool.fromEnvironment('SIMULATE_ERROR');
  static const _baseUrl = 'https://dummyjson.com';
  static const _fields = 'name,image,cuisine,prepTimeMinutes,rating';

  /// When true, every request gets a random delay of 0–3000 ms.
  bool slowNetwork = false;

  final _random = Random();

  /// Fetches the first 10 recipes, search results, or the recipes for [tag].
  Future<List<Recipe>> fetchRecipes({
    String query = '',
    String? tag,
    RecipeSort sort = RecipeSort.defaultOrder,
    int requestId = 0,
  }) async {
    final q = tag == null ? query.trim() : '';
    final path = switch ((tag, q)) {
      (final String tag, _) => '/recipes/tag/${Uri.encodeComponent(tag)}',
      (null, '') => '/recipes',
      (null, _) => '/recipes/search',
    };
    final (field, order) = switch (sort) {
      RecipeSort.defaultOrder => (null, null),
      RecipeSort.rating => ('rating', 'desc'),
      RecipeSort.prepTime => ('prepTimeMinutes', 'asc'),
      RecipeSort.name => ('name', 'asc'),
    };
    final params = {
      'select': _fields,
      if (tag == null && q.isEmpty) 'limit': '10',
      if (q.isNotEmpty) 'q': q,
      if (field != null && order != null) ...{'sortBy': field, 'order': order},
    };
    final sortText = field == null ? '' : ' sortBy=$field order=$order';
    final json = await _getJson(
      path,
      params,
      (delay) => logSearch(requestId, '→', q, '$delay$sortText', tag: tag),
    ) as Map<String, dynamic>;
    final list = json['recipes'] as List<dynamic>;
    return list
        .map((item) => Recipe.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<String>> fetchTags() async {
    final json = await _getJson(
      '/recipes/tags',
      {},
      (delay) => logTags('→', delay),
    ) as List<dynamic>;
    return List<String>.from(json);
  }

  Future<Object?> _getJson(
    String path,
    Map<String, String> params,
    void Function(String) logRequest,
  ) async {
    final query = simulateError ? <String, String>{} : params;
    var delayText = 'delay=-';
    if (slowNetwork) {
      final delay = _random.nextInt(3001);
      query['delay'] = '$delay';
      delayText = 'delay=$delay ms';
    }

    final uri = Uri.parse('$_baseUrl${simulateError ? '/http/503' : path}')
        .replace(queryParameters: query.isEmpty ? null : query);
    logRequest(delayText);

    final http.Response response;
    try {
      response = await http.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const RecipeApiException(
        'Server neodpovedá. Skúste to o chvíľu znova.',
      );
    } on http.ClientException {
      throw const RecipeApiException(
        'Nepodarilo sa pripojiť k serveru. Skontrolujte internetové pripojenie.',
      );
    }

    if (response.statusCode != 200) {
      throw RecipeApiException(
        'Server vrátil chybu ${response.statusCode}. Skúste to neskôr.',
      );
    }

    return jsonDecode(response.body);
  }
}
