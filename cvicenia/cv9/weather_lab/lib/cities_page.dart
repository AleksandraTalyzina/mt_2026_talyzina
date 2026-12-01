import 'dart:async';

import 'package:flutter/material.dart';

import 'city_detail_page.dart';
import 'city_repository.dart';
import 'models.dart';
import 'search_page.dart';
import 'settings_page.dart';
import 'settings_store.dart';
import 'weather_api.dart';
import 'weather_cache.dart';
import 'weather_ui.dart';

/// "My cities" with their weather. Gets everything through the constructor –
/// it does not know whether the cities live in memory, SQLite or on a server.
class CitiesPage extends StatefulWidget {
  const CitiesPage({
    super.key,
    required this.api,
    required this.cities,
    required this.cache,
    required this.settingsStore,
    required this.initialSettings,
    required this.onlineChanges,
  });

  final OpenMeteoApi api;
  final CityRepository cities;
  final WeatherCache cache;
  final SettingsStore settingsStore;
  final Settings initialSettings;
  final Stream<bool> onlineChanges; // true = some network is connected

  @override
  State<CitiesPage> createState() => _CitiesPageState();
}

class _CitiesPageState extends State<CitiesPage> {
  // own state instead of FutureBuilder
  List<City> _cities = const [];
  Map<int, CachedWeather> _weather = const {}; // key = city id
  late Settings _settings = widget.initialSettings;
  bool _started = false; // local data loaded
  bool _loading = false;
  bool _offline = false;
  String? _error;

  late int _secondsLeft = _settings.refreshEvery;
  StreamSubscription<int>? _ticker;
  StreamSubscription<bool>? _online;
  Future<void>? _refreshing; // the running refresh – no second one at once

  @override
  void initState() {
    super.initState();
    _ticker = Stream.periodic(
      const Duration(seconds: 1),
      (i) => i,
    ).listen((_) => _tick());
    // the network is back → refresh at once, don't wait for the timer
    _online = widget.onlineChanges.listen((online) {
      if (online && _offline) _refresh();
    });
    _start();
  }

  @override
  void dispose() {
    _ticker?.cancel(); // otherwise it ticks forever
    _online?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    // 1. local data first – the list appears at once
    final cities = await widget.cities.getAll();
    final cached = await widget.cache.loadAll();
    if (!mounted) return;
    setState(() {
      _cities = cities;
      _weather = cached;
      _started = true;
    });
    // 2. then fresh data from the server
    await _refresh();
  }

  void _tick() {
    if (_settings.refreshEvery == 0 || _refreshing != null) return;
    setState(() => _secondsLeft--);
    if (_secondsLeft <= 0) _refresh();
  }

  Future<void> _refresh() =>
      _refreshing ??= _loadWeather().whenComplete(() => _refreshing = null);

  Future<void> _loadWeather() async {
    setState(() => _loading = true);
    final cities = _cities;
    try {
      final fresh = await Future.wait([
        for (final city in cities) widget.api.currentWeather(city),
      ]);
      final now = DateTime.now();
      // a city may have been removed while we were waiting
      final current = {for (final c in _cities) c.id};
      final updated = {
        for (final (i, city) in cities.indexed)
          if (current.contains(city.id))
            city.id!: CachedWeather(weather: fresh[i], fetchedAt: now),
      };
      for (final city in cities) {
        final weather = updated[city.id];
        if (weather != null) await widget.cache.save(city, weather.weather);
      }
      if (!mounted) return;
      setState(() {
        _weather = {..._weather, ...updated};
        _offline = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = true; // keep showing the cached weather
        _error = e.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _secondsLeft = _settings.refreshEvery;
        });
      }
    }
  }

  /// Weather of one newly added city (no need to download all of them).
  Future<void> _loadOne(City city) async {
    try {
      final weather = await widget.api.currentWeather(city);
      await widget.cache.save(city, weather);
      if (!mounted) return;
      setState(
        () => _weather = {
          ..._weather,
          city.id!: CachedWeather(weather: weather, fetchedAt: DateTime.now()),
        },
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = true;
        _error = e.message;
      });
    }
  }

  Future<void> _openSearch() async {
    final city = await Navigator.push<City>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SearchPage(api: widget.api, fahrenheit: _settings.fahrenheit),
      ),
    );
    if (city == null || !mounted) return;
    if (_cities.any(city.isSamePlace)) {
      _showMessage('${city.name} is already in your cities');
      return;
    }
    final saved = await widget.cities.add(city); // returns the city with id
    if (!mounted) return;
    setState(() => _cities = [..._cities, saved]);
    await _loadOne(saved);
  }

  Future<void> _remove(City city) async {
    setState(() {
      _cities = [..._cities]..removeWhere((c) => c.id == city.id);
      _weather = {..._weather}..remove(city.id);
    });
    await widget.cities.remove(city); // the cache row goes too (CASCADE)
    if (mounted) _showMessage('${city.name} removed');
  }

  // onReorderItem: newIndex is already adjusted for the removed item
  // (the older onReorder needed `if (newIndex > oldIndex) newIndex--;`)
  Future<void> _move(int oldIndex, int newIndex) async {
    final cities = [..._cities];
    cities.insert(newIndex, cities.removeAt(oldIndex));
    setState(() => _cities = cities); // UI first
    await widget.cities.saveOrder(cities); // then disk
  }

  Future<void> _openSettings() async {
    final settings = await Navigator.push<Settings>(
      context,
      MaterialPageRoute(builder: (_) => SettingsPage(settings: _settings)),
    );
    if (settings == null || !mounted) return;
    setState(() {
      _settings = settings;
      _secondsLeft = settings.refreshEvery;
    });
    await widget.settingsStore.save(settings);
  }

  void _openDetail(City city) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CityDetailPage(
          city: city,
          api: widget.api,
          fahrenheit: _settings.fahrenheit,
          cached: _weather[city.id],
        ),
      ),
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// The oldest weather on the screen – "data from" in the offline strip.
  DateTime? get _dataFrom {
    final times = [for (final c in _cities) _weather[c.id]?.fetchedAt]
        .whereType<DateTime>();
    if (times.isEmpty) return null;
    return times.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weather'),
        actions: [
          IconButton(
            tooltip: 'Search city',
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: _loading
              ? const LinearProgressIndicator()
              : const SizedBox(height: 4),
        ),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (!_started) return const Center(child: CircularProgressIndicator());

    if (_cities.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No cities yet'),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _openSearch,
              icon: const Icon(Icons.search),
              label: const Text('Search city'),
            ),
          ],
        ),
      );
    }

    final dataFrom = _dataFrom;
    // network error and nothing in the cache → nothing to show
    if (_offline && dataFrom == null) {
      return ErrorView(message: _error ?? 'Offline', onRetry: _refresh);
    }

    final desktop = switch (Theme.of(context).platform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_offline)
          OfflineBanner(fetchedAt: dataFrom, message: _error, onRetry: _refresh)
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              _settings.refreshEvery == 0
                  ? 'Automatic refresh off'
                  : 'Next refresh in $_secondsLeft s',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ReorderableListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _cities.length,
              onReorderItem: _move,
              itemBuilder: (context, i) {
                final city = _cities[i];
                return Dismissible(
                  key: ValueKey(city.id), // database id, not the index
                  direction: DismissDirection.endToStart,
                  background: const _DeleteBackground(),
                  onDismissed: (_) => _remove(city),
                  // long press anywhere on the row starts moving it
                  child: ReorderableDelayedDragStartListener(
                    index: i,
                    child: WeatherTile(
                      city: city,
                      weather: _weather[city.id]?.weather,
                      fahrenheit: _settings.fahrenheit,
                      onTap: () => _openDetail(city),
                      // desktop: a handle on the right (mouse drag)
                      dragHandle: desktop
                          ? ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.only(left: 12),
                                child: Icon(Icons.drag_handle),
                              ),
                            )
                          : null,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class WeatherTile extends StatelessWidget {
  const WeatherTile({
    super.key,
    required this.city,
    required this.weather,
    required this.fahrenheit,
    required this.onTap,
    this.dragHandle,
  });

  final City city;
  final CurrentWeather? weather; // null = never downloaded yet
  final bool fahrenheit;
  final VoidCallback onTap;
  final Widget? dragHandle;

  @override
  Widget build(BuildContext context) {
    final w = weather;
    final described = w == null ? null : describeWeather(w.code);
    return ListTile(
      onTap: onTap,
      leading: Icon(
        described?.icon ?? Icons.cloud_queue,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(city.name),
      subtitle: Text(
        w == null
            ? 'No data yet'
            : '${described!.label} · wind ${w.windSpeed.round()} km/h',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            w == null
                ? '–'
                : formatTemperature(w.temperature, fahrenheit: fahrenheit),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          ?dragHandle,
        ],
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.errorContainer,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Icon(Icons.delete, color: scheme.onErrorContainer),
    );
  }
}
