import 'package:flutter/material.dart';

import 'city_detail_page.dart';
import 'models.dart';
import 'weather_api.dart';
import 'weather_ui.dart';

/// Finds a city by name. Returns the chosen City via Navigator.pop.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.api, required this.fahrenheit});

  final OpenMeteoApi api;
  final bool fahrenheit;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  Future<List<City>>? _results; // null = not searched yet
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _query = query;
      _results = widget.api.searchCities(query);
    });
  }

  Future<void> _openDetail(City city) async {
    final added = await Navigator.push<City>(
      context,
      MaterialPageRoute(
        builder: (_) => CityDetailPage(
          city: city,
          api: widget.api,
          fahrenheit: widget.fahrenheit,
          canAdd: true,
        ),
      ),
    );
    if (added == null || !mounted) return;
    Navigator.pop(context, added);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'City name',
            border: InputBorder.none,
          ),
          onSubmitted: (_) => _search(),
        ),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
        ],
      ),
      body: _results == null
          ? const Center(child: Text('Type a city name and press Enter'))
          : FutureBuilder<List<City>>(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ErrorView(
                    message: '${snapshot.error}',
                    onRetry: _search,
                  );
                }
                final cities = snapshot.data!;
                if (cities.isEmpty) {
                  return Center(child: Text('No city named "$_query"'));
                }
                return ListView.builder(
                  itemCount: cities.length,
                  itemBuilder: (context, i) => ListTile(
                    leading: const Icon(Icons.location_city),
                    title: Text(cities[i].name),
                    subtitle: Text(cities[i].region),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openDetail(cities[i]),
                  ),
                );
              },
            ),
    );
  }
}
