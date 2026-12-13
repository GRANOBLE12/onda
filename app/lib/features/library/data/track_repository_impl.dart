import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/services.dart';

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
    return rows.map(Track.fromMap).toList(growable: false);
  }

  @override
  Future<List<Track>> scan() async {
    final tracks = await _source.query();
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
