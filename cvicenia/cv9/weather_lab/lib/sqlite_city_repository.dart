import 'package:sqflite/sqflite.dart';

import 'city_repository.dart';
import 'models.dart';

class SqliteCityRepository implements CityRepository {
  SqliteCityRepository(this._db);

  final Database _db;

  @override
  Future<List<City>> getAll() async {
    final rows = await _db.query('cities', orderBy: 'position');
    return [for (final row in rows) City.fromMap(row)];
  }

  @override
  Future<City> add(City city) async {
    final count =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM cities'),
        ) ??
        0;
    final id = await _db.insert('cities', {...city.toMap(), 'position': count});
    return city.copyWith(id: id);
  }

  // values only through whereArgs – never build SQL from strings
  @override
  Future<void> remove(City city) =>
      _db.delete('cities', where: 'id = ?', whereArgs: [city.id]);

  // transaction – the whole order changes, or nothing
  @override
  Future<void> saveOrder(List<City> cities) => _db.transaction((txn) async {
    final batch = txn.batch();
    for (final (i, c) in cities.indexed) {
      batch.update(
        'cities',
        {'position': i},
        where: 'id = ?',
        whereArgs: [c.id],
      );
    }
    await batch.commit(noResult: true);
  });
}
