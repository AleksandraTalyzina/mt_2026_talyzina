import 'package:flutter/material.dart';

import 'models.dart';
import 'weather_api.dart';
import 'weather_ui.dart';

/// Weather of one city. With [cached] it shows the last known weather
/// at once and also when the network fails.
class CityDetailPage extends StatefulWidget {
  const CityDetailPage({
    super.key,
    required this.city,
    required this.api,
    required this.fahrenheit,
    this.cached,
    this.canAdd = false,
  });

  final City city;
  final OpenMeteoApi api;
  final bool fahrenheit;
  final CachedWeather? cached;
  final bool canAdd; // opened from search → "Add to my cities"

  @override
  State<CityDetailPage> createState() => _CityDetailPageState();
}

class _CityDetailPageState extends State<CityDetailPage> {
  late CachedWeather? _weather = widget.cached;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final weather = await widget.api.currentWeather(widget.city);
      if (!mounted) return;
      setState(() {
        _weather = CachedWeather(weather: weather, fetchedAt: DateTime.now());
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.city.name),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: _loading
              ? const LinearProgressIndicator()
              : const SizedBox(height: 4),
        ),
      ),
      body: _buildBody(context),
      floatingActionButton: widget.canAdd
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.pop(context, widget.city),
              icon: const Icon(Icons.add),
              label: const Text('Add to my cities'),
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context) {
    final cached = _weather;
    if (cached == null) {
      return _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : const Center(child: CircularProgressIndicator());
    }
    final weather = cached.weather;
    final described = describeWeather(weather.code);
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_error != null)
            OfflineBanner(
              fetchedAt: cached.fetchedAt,
              message: _error,
              onRetry: _load,
            ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(widget.city.region, style: theme.textTheme.titleSmall),
                const SizedBox(height: 24),
                Icon(
                  described.icon,
                  size: 96,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  formatTemperature(
                    weather.temperature,
                    fahrenheit: widget.fahrenheit,
                  ),
                  style: theme.textTheme.displaySmall,
                ),
                Text(described.label, style: theme.textTheme.titleMedium),
                const SizedBox(height: 24),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.air),
                        title: const Text('Wind'),
                        trailing: Text(
                          '${weather.windSpeed.toStringAsFixed(1)} km/h',
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.place),
                        title: const Text('Coordinates'),
                        trailing: Text(
                          '${widget.city.latitude.toStringAsFixed(2)}, '
                          '${widget.city.longitude.toStringAsFixed(2)}',
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.schedule),
                        title: const Text('Updated (UTC)'),
                        trailing: Text(formatTime(weather.time)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
