import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Called once in main(); the Database is passed to the repositories.
/// [path] – tests pass `inMemoryDatabasePath`.
Future<Database> openAppDatabase({String? path}) async {
  path ??= join(await getDatabasesPath(), 'weather.db');
  return openDatabase(
    path,
    version: 1,
    // SQLite enforces foreign keys (ON DELETE CASCADE) only with this pragma
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    // runs only when the database file does not exist yet
    onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE cities(
          id        INTEGER PRIMARY KEY AUTOINCREMENT,
          name      TEXT NOT NULL,   region    TEXT NOT NULL,
          latitude  REAL NOT NULL,   longitude REAL NOT NULL,
          position  INTEGER NOT NULL)''');
      await db.execute('''
        CREATE TABLE weather_cache(
          city_id    INTEGER PRIMARY KEY
                     REFERENCES cities(id) ON DELETE CASCADE,
          json       TEXT NOT NULL,
          fetched_at INTEGER NOT NULL)''');

      final batch = db.batch();
      for (final (i, city) in defaultCities.indexed) {
        batch.insert('cities', {...city.toMap(), 'position': i});
      }
      await batch.commit(noResult: true);
    },
    // version 2+: onUpgrade: (db, oldVersion, newVersion) async { ... }
  );
}
