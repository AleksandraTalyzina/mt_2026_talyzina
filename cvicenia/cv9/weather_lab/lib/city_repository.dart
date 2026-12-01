import 'models.dart';

/// Where "my cities" are stored. Screens know only this interface.
abstract interface class CityRepository {
  Future<List<City>> getAll(); // in the user's order
  Future<City> add(City city); // returns the city with its id
  Future<void> remove(City city);
  Future<void> saveOrder(List<City> cities);
}

/// Works at once, but the data are lost after a restart.
/// Stays here for tests.
class InMemoryCityRepository implements CityRepository {
  InMemoryCityRepository([List<City> initial = const []]) {
    for (final city in initial) {
      _cities.add(city.copyWith(id: _nextId++));
    }
  }

  final _cities = <City>[];
  var _nextId = 1;

  @override
  Future<List<City>> getAll() async => List.of(_cities);

  @override
  Future<City> add(City city) async {
    final saved = city.copyWith(id: _nextId++);
    _cities.add(saved);
    return saved;
  }

  @override
  Future<void> remove(City city) async =>
      _cities.removeWhere((c) => c.id == city.id);

  @override
  Future<void> saveOrder(List<City> cities) async {
    final ids = [for (final c in cities) c.id];
    _cities.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
  }
}
