import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/local_db.dart';
import '../domain/track.dart';
import '../domain/track_repository.dart';

/// Lee el MediaStore de Android por un canal nativo (código Kotlin en MainActivity).
class MediaStoreSource {
  static const _channel = MethodChannel('onda/media');

  Future<List<Track>> query() async {
    final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>('queryTracks') ?? const [];
    return raw.map(Track.fromMap).toList(growable: false);
  }

  Future<Uint8List?> artwork(int id, int size) =>
      _channel.invokeMethod<Uint8List>('artwork', <String, Object>{'id': id, 'size': size});
}

class TrackRepositoryImpl implements TrackRepository {
  TrackRepositoryImpl(this._db, this._source);

  final LocalDb _db;
  final MediaStoreSource _source;

  // Caché en memoria de carátulas (las 300 más recientes).
  final _art = LinkedHashMap<String, Future<Uint8List?>>();
  static const _maxArt = 300;

  @override
  Future<List<Track>> cached() async {
    final rows = await _db.db.query('tracks', orderBy: 'title COLLATE NOCASE');
    return _withEdits(rows.map(Track.fromMap).toList());
  }

  /// Aplica los nombres corregidos y reordena por título.
  Future<List<Track>> _withEdits(List<Track> tracks) async {
    final rows = await _db.db.query('track_edits');
    if (rows.isEmpty) return List.unmodifiable(tracks);
    final edits = {for (final r in rows) r['trackId'] as int: r};
    final out = [
      for (final t in tracks)
        if (edits[t.id] case final e?)
          t.copyWith(title: e['title'] as String?, artist: e['artist'] as String?, album: e['album'] as String?)
        else
          t,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return List.unmodifiable(out);
  }

  @override
  Future<Track> saveEdit(Track track, {required String title, required String artist, required String album}) async {
    String? clean(String v) => v.trim().isEmpty ? null : v.trim();
    await _db.db.insert(
      'track_edits',
      {'trackId': track.id, 'title': clean(title), 'artist': clean(artist), 'album': clean(album)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    // La letra guardada pudo ser de otra canción con el nombre viejo: se busca de nuevo.
    await _db.db.delete('lyrics', where: 'trackId = ? AND source = ?', whereArgs: [track.id, 'lrclib']);
    return track.copyWith(title: clean(title), artist: clean(artist), album: clean(album));
  }

  @override
  Future<void> rememberNames(int trackId, {required String title, required String artist}) => _db.db.insert(
        'track_edits',
        {'trackId': trackId, 'title': title.trim().isEmpty ? null : title.trim(), 'artist': artist.trim().isEmpty ? null : artist.trim()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<List<Track>> scan() async {
    final tracks = await _withEdits(await _source.query());
    await _db.db.transaction((txn) async {
      final batch = txn.batch();
      batch.delete('tracks');
      for (final t in tracks) {
        batch.insert('tracks', t.toMap());
      }
      await batch.commit(noResult: true);
    });
    return tracks;
  }

  @override
  Future<Uint8List?> artwork(int trackId, {int size = 160}) {
    final key = '$trackId@$size';
    final hit = _art.remove(key);
    if (hit != null) {
      _art[key] = hit;
      return hit;
    }
    final future = _source.artwork(trackId, size).catchError((Object _) => null);
    _art[key] = future;
    if (_art.length > _maxArt) _art.remove(_art.keys.first);
    return future;
  }
}
