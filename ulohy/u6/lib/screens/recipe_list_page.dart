import 'dart:async';

import 'package:flutter/material.dart';

import '../models/recipe.dart';
import '../services/recipe_api.dart';
import '../services/search_log.dart';

typedef _RecipeSelection = ({String query, String? tag, RecipeSort sort});

extension on RecipeSort {
  String get label => switch (this) {
    RecipeSort.defaultOrder => 'Predvolené',
    RecipeSort.rating => 'Hodnotenie ↓',
    RecipeSort.prepTime => 'Čas prípravy ↑',
    RecipeSort.name => 'Názov A–Z',
  };
}

class RecipeListPage extends StatefulWidget {
  const RecipeListPage({super.key, required this.api});

  final RecipeApi api;

  @override
  State<RecipeListPage> createState() => _RecipeListPageState();
}

class _RecipeListPageState extends State<RecipeListPage> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  int _requestCounter = 0; // id of the newest request
  String? _tag;
  RecipeSort _sort = RecipeSort.defaultOrder;

  ({List<Recipe> recipes, _RecipeSelection selection})? _results;
  bool _loading = true;
  String? _error;

  List<String>? _tags;
  bool _tagsLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadTags();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    // An in-flight response can arrive before the debounce timer fires.
    final id = ++_requestCounter;
    setState(() {
      _tag = null;
      _loading = true;
      _error = null;
    });
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _load(requestId: id),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    _load();
  }

  void _selectTag(String? tag) {
    if (_tag == tag && _searchController.text.isEmpty) return;
    FocusScope.of(context).unfocus();
    _searchController.clear();
    _tag = tag;
    _load();
  }

  void _selectSort(RecipeSort sort) {
    if (_sort == sort) return;
    _sort = sort;
    _load();
  }

  Future<void> _loadTags() async {
    if (_tagsLoading) return;
    setState(() => _tagsLoading = true);
    try {
      final tags = await widget.api.fetchTags();
      if (!mounted) return;
      logTags('←', '${tags.length} tagov');
      setState(() {
        _tags = tags;
        _tagsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      logTags('←', 'chyba: $e');
      setState(() => _tagsLoading = false);
    }
  }

  Future<void> _load({int? requestId}) async {
    _debounce?.cancel();
    final id = requestId ?? ++_requestCounter;
    final selection = (
      query: _searchController.text.trim(),
      tag: _tag,
      sort: _sort,
    );
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recipes = await widget.api.fetchRecipes(
        query: selection.query,
        tag: selection.tag,
        sort: selection.sort,
        requestId: id,
      );
      if (!mounted) return;
      // a newer request was sent meanwhile -> this answer is too old
      if (id != _requestCounter) {
        logSearch(
          id,
          '←',
          selection.query,
          '${countResults(recipes.length)} ZAHODENÉ (aktuálna je #$_requestCounter)',
          tag: selection.tag,
        );
        return;
      }
      logSearch(
        id,
        '←',
        selection.query,
        '${countResults(recipes.length)} ZOBRAZENÉ',
        tag: selection.tag,
      );
      // the old list is replaced only after a successful response
      setState(() {
        _results = (recipes: recipes, selection: selection);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (id != _requestCounter) {
        logSearch(
          id,
          '←',
          selection.query,
          'chyba ZAHODENÉ (aktuálna je #$_requestCounter)',
          tag: selection.tag,
        );
        return;
      }
      logSearch(
        id,
        '←',
        selection.query,
        'chyba ZOBRAZENÉ: $e',
        tag: selection.tag,
      );
      final showRetry = _results == null || selection.tag != null;
      setState(() {
        _loading = false;
        if (showRetry) _error = '$e';
      });
      if (!showRetry) {
        // keep the old data, just tell the user
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Načítanie zlyhalo. $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recepty'),
        actions: [
          const Text('Pomalá sieť'),
          Tooltip(
            message: 'Náhodné oneskorenie 0–3 s pri každej požiadavke',
            child: Switch(
              key: const Key('slowNetworkSwitch'),
              value: widget.api.slowNetwork,
              onChanged: (value) {
                setState(() => widget.api.slowNetwork = value);
              },
            ),
          ),
          PopupMenuButton<RecipeSort>(
            tooltip: 'Triedenie',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: _selectSort,
            itemBuilder: (context) => [
              for (final sort in RecipeSort.values)
                CheckedPopupMenuItem(
                  value: sort,
                  checked: _sort == sort,
                  child: Text(sort.label),
                ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: ValueListenableBuilder(
              valueListenable: _searchController,
              builder: (context, value, child) => TextField(
                key: const Key('searchField'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Hľadať recept',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: value.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          tooltip: 'Vymazať',
                          onPressed: _clearSearch,
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
          _buildTags(),
          if (_results case final results?)
            _buildSummary(results.selection, results.recipes.length),
          if (_error case final message? when _results != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(child: Text(message)),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Skúsiť znova'),
                  ),
                ],
              ),
            ),
          // old results stay visible, a thin bar shows that a request runs
          SizedBox(
            height: 4,
            child: _loading && _results != null
                ? const LinearProgressIndicator()
                : null,
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildTags() {
    final tags = _tags;
    final Widget content;
    if (_tagsLoading) {
      content = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (tags == null) {
      content = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          const Text('Tagy sa nepodarilo načítať'),
          TextButton(onPressed: _loadTags, child: const Text('Skúsiť znova')),
        ],
      );
    } else if (tags.isEmpty) {
      content = const Text('Žiadne tagy');
    } else {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final tag in [null, ...tags])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(tag ?? 'Všetky'),
                  selected: _tag == tag,
                  onSelected: (_) => _selectTag(tag),
                ),
              ),
          ],
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      child: content,
    );
  }

  Widget _buildSummary(_RecipeSelection selection, int count) {
    final mode = switch ((selection.tag, selection.query)) {
      (final String tag, _) => 'Tag: $tag',
      (null, '') => 'Všetky recepty',
      (null, final query) => 'Hľadanie: „$query“',
    };
    final countText = switch (count) {
      1 => '1 recept',
      >= 2 && <= 4 => '$count recepty',
      _ => '$count receptov',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '$mode • ${selection.sort.label} • $countText',
          style: Theme.of(context).textTheme.bodySmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_results case final results?) {
      final (:recipes, :selection) = results;
      return RefreshIndicator(
        onRefresh: _load,
        child: recipes.isEmpty
            ? ListView(
                // pull-to-refresh works even with nothing in the list
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  EmptyView(query: selection.query, tag: selection.tag),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: recipes.length,
                itemBuilder: (context, index) =>
                    RecipeTile(recipe: recipes[index]),
              ),
      );
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ErrorView(message: _error ?? '', onRetry: _load);
  }
}

class RecipeTile extends StatelessWidget {
  const RecipeTile({super.key, required this.recipe});

  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          recipe.image,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => const SizedBox(
            width: 56,
            height: 56,
            child: Icon(Icons.restaurant),
          ),
        ),
      ),
      title: Text(recipe.name),
      subtitle: Text('${recipe.cuisine} • ${recipe.prepTimeMinutes} min'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star, color: Colors.amber, size: 20),
          const SizedBox(width: 4),
          Text(recipe.rating.toStringAsFixed(1)),
        ],
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.query, this.tag});

  final String query;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final message = switch (tag) {
      final String tag => 'S tagom „$tag“ nie je žiadny recept.',
      null when query.isNotEmpty => 'Pre „$query“ sa nenašiel žiadny recept.',
      null => 'Nenašiel sa žiadny recept.',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 24),
      child: Column(
        children: [
          const Icon(Icons.search_off, size: 64),
          const SizedBox(height: 16),
          Text(
            message,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 64),
            const SizedBox(height: 16),
            Text(
              'Recepty sa nepodarilo načítať',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Skúsiť znova'),
            ),
          ],
        ),
      ),
    );
  }
}
