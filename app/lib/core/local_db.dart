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
      version: 1,
      onCreate: (db, version) async {
        final batch = db.batch();
        batch.execute('CREATE TABLE tracks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, artist TEXT NOT NULL, '
            'album TEXT NOT NULL, albumId INTEGER NOT NULL, duration INTEGER NOT NULL, uri TEXT NOT NULL, dateAdded INTEGER NOT NULL)');
        batch.execute('CREATE TABLE favorites(trackId INTEGER PRIMARY KEY, addedAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE recents(trackId INTEGER PRIMARY KEY, playedAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE playlists(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, createdAt INTEGER NOT NULL)');
        batch.execute('CREATE TABLE playlist_tracks(playlistId INTEGER NOT NULL, trackId INTEGER NOT NULL, '
            'position INTEGER NOT NULL, PRIMARY KEY(playlistId, trackId))');
        await batch.commit(noResult: true);
      },
    );
    return LocalDb._(db);
  }
}
