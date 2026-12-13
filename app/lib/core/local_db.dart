import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Base de datos SQLite dentro del teléfono. Guarda solo referencias:
/// las canciones siguen en su carpeta original.
class LocalDb {
  LocalDb._(this.db);

  final Database db;

  static Future<LocalDb> open() async {
    final path = p.join(await getDatabasesPath(), 'onda.db');
    final db = await openDatabase(
      path,
      version: 3,
      onCreate: (db, version) async {
        final batch = db.batch();
        batch.execute('CREATE TABLE tracks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, artist TEXT NOT NULL, '
            'album TEXT NOT NULL, albumId INTEGER NOT NULL, duration INTEGER NOT NULL, uri TEXT NOT NULL, dateAdded INTEGER NOT NULL, '
            'folder TEXT NOT NULL DEFAULT \'\')');
        batch.execute('CREATE TABLE favorites(trackId INTEGER PRIMARY KEY, addedAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE recents(trackId INTEGER PRIMARY KEY, playedAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE playlists(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, createdAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE playlist_tracks(playlistId INTEGER NOT NULL, trackId INTEGER NOT NULL, '
            'position INTEGER NOT NULL, PRIMARY KEY(playlistId, trackId))');
        _createV3(batch);
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // v2: se agrega la carpeta de cada canción. La tabla tracks es solo una copia
        // del índice de Android, así que se puede agregar la columna sin perder nada.
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE tracks ADD COLUMN folder TEXT NOT NULL DEFAULT ''");
        }
        // v3: nombres corregidos por la persona y letras guardadas.
        if (oldVersion < 3) {
          final batch = db.batch();
          _createV3(batch);
          await batch.commit(noResult: true);
        }
      },
    );
    return LocalDb._(db);
  }

  static void _createV3(Batch batch) {
    batch.execute('CREATE TABLE IF NOT EXISTS track_edits(trackId INTEGER PRIMARY KEY, title TEXT, artist TEXT, album TEXT)');
    batch.execute('CREATE TABLE IF NOT EXISTS lyrics(trackId INTEGER PRIMARY KEY, synced TEXT, plain TEXT, '
        'source TEXT NOT NULL, savedAt INTEGER NOT NULL)');
  }
}
