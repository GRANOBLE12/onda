import 'package:sqflite/sqflite.dart';

import '../../../core/local_db.dart';

class Playlist {
  const Playlist({required this.id, required this.name, required this.count});
  final int id;
  final String name;
  final int count;
}

/// Repository de favoritas, recientes y listas propias (SQLite local).
class PlaylistRepository {
  PlaylistRepository(this._db);

  final LocalDb _db;
  Database get _d => _db.db;

  // ---- Favoritas ----
  Future<Set<int>> favoriteIds() async {
    final rows = await _d.query('favorites', columns: ['trackId'], orderBy: 'addedAt DESC');
    return rows.map((r) => r['trackId'] as int).toSet();
  }

  Future<List<int>> favoritesOrdered() async {
    final rows = await _d.query('favorites', columns: ['trackId'], orderBy: 'addedAt DESC');
    return rows.map((r) => r['trackId'] as int).toList();
  }

  Future<bool> toggleFavorite(int trackId) async {
    final removed = await _d.delete('favorites', where: 'trackId = ?', whereArgs: [trackId]);
    if (removed > 0) return false;
    await _d.insert('favorites', {'trackId': trackId, 'addedAt': DateTime.now().millisecondsSinceEpoch});
    return true;
  }

  // ---- Recientes ----
  Future<void> addRecent(int trackId) async {
    await _d.insert('recents', {'trackId': trackId, 'playedAt': DateTime.now().millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace);
    // Solo se guardan las 100 más recientes.
    await _d.execute('DELETE FROM recents WHERE trackId NOT IN (SELECT trackId FROM recents ORDER BY playedAt DESC LIMIT 100)');
  }

  Future<List<int>> recentIds({int limit = 50}) async {
    final rows = await _d.query('recents', columns: ['trackId'], orderBy: 'playedAt DESC', limit: limit);
    return rows.map((r) => r['trackId'] as int).toList();
  }

  // ---- Listas propias ----
  Future<List<Playlist>> playlists() async {
    final rows = await _d.rawQuery('SELECT p.id, p.name, COUNT(pt.trackId) AS n FROM playlists p '
        'LEFT JOIN playlist_tracks pt ON pt.playlistId = p.id GROUP BY p.id ORDER BY p.createdAt DESC');
    return rows
        .map((r) => Playlist(id: r['id'] as int, name: r['name'] as String, count: (r['n'] as int?) ?? 0))
        .toList();
  }

  Future<int> createPlaylist(String name) =>
      _d.insert('playlists', {'name': name.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch});

  Future<void> renamePlaylist(int id, String name) =>
      _d.update('playlists', {'name': name.trim()}, where: 'id = ?', whereArgs: [id]);

  Future<void> deletePlaylist(int id) async {
    await _d.transaction((txn) async {
      await txn.delete('playlist_tracks', where: 'playlistId = ?', whereArgs: [id]);
      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<int>> playlistTrackIds(int playlistId) async {
    final rows = await _d.query('playlist_tracks',
        columns: ['trackId'], where: 'playlistId = ?', whereArgs: [playlistId], orderBy: 'position');
    return rows.map((r) => r['trackId'] as int).toList();
  }

  Future<void> addToPlaylist(int playlistId, int trackId) async {
    final r = await _d.rawQuery(
        'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM playlist_tracks WHERE playlistId = ?', [playlistId]);
    final next = (r.first['next'] as int?) ?? 0;
    await _d.insert('playlist_tracks', {'playlistId': playlistId, 'trackId': trackId, 'position': next},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeFromPlaylist(int playlistId, int trackId) =>
      _d.delete('playlist_tracks', where: 'playlistId = ? AND trackId = ?', whereArgs: [playlistId, trackId]);

  Future<void> reorder(int playlistId, List<int> trackIds) async {
    await _d.transaction((txn) async {
      for (var i = 0; i < trackIds.length; i++) {
        await txn.update('playlist_tracks', {'position': i},
            where: 'playlistId = ? AND trackId = ?', whereArgs: [playlistId, trackIds[i]]);
      }
    });
  }
}
