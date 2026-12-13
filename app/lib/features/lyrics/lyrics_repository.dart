import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../core/local_db.dart';
import '../library/domain/track.dart';

class LyricLine {
  const LyricLine(this.time, this.text);
  final Duration time;
  final String text;
}

class Lyrics {
  const Lyrics({this.lines = const [], this.plain = '', required this.source});

  /// Líneas con tiempo (letra sincronizada). Vacío si solo hay texto plano.
  final List<LyricLine> lines;
  final String plain;

  /// 'lrclib' (internet) o 'manual' (pegada por la persona).
  final String source;

  bool get synced => lines.isNotEmpty;
  bool get isEmpty => lines.isEmpty && plain.trim().isEmpty;

  /// Índice de la línea que suena en [position].
  int indexAt(Duration position) {
    var lo = 0, hi = lines.length - 1, ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= position) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }

  /// Convierte el formato LRC "[mm:ss.xx] texto" en líneas con tiempo.
  static List<LyricLine> parseLrc(String lrc) {
    final tag = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final out = <LyricLine>[];
    for (final raw in const LineSplitter().convert(lrc)) {
      final matches = tag.allMatches(raw).toList();
      if (matches.isEmpty) continue;
      final text = raw.substring(matches.last.end).trim();
      for (final m in matches) {
        final frac = m.group(3) ?? '0';
        final ms = int.parse(frac.padRight(3, '0').substring(0, 3));
        out.add(LyricLine(
          Duration(minutes: int.parse(m.group(1)!), seconds: int.parse(m.group(2)!), milliseconds: ms),
          text,
        ));
      }
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }
}

/// Letras: primero las guardadas en el teléfono; si no hay, se buscan en LRCLIB
/// (base gratuita de letras sincronizadas) y se guardan para verlas sin internet.
class LyricsRepository {
  LyricsRepository(this._db);

  final LocalDb _db;
  Database get _d => _db.db;

  Future<Lyrics?> cached(int trackId) async {
    final rows = await _d.query('lyrics', where: 'trackId = ?', whereArgs: [trackId]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return Lyrics(
      lines: Lyrics.parseLrc((r['synced'] as String?) ?? ''),
      plain: (r['plain'] as String?) ?? '',
      source: r['source'] as String,
    );
  }

  Future<void> _save(int trackId, {String? synced, String? plain, required String source}) => _d.insert(
        'lyrics',
        {
          'trackId': trackId,
          'synced': synced,
          'plain': plain,
          'source': source,
          'savedAt': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  /// Letra pegada a mano. Si trae tiempos "[00:12.34]" se usa sincronizada.
  Future<Lyrics> saveManual(int trackId, String text) async {
    final lines = Lyrics.parseLrc(text);
    await _save(trackId, synced: lines.isNotEmpty ? text : null, plain: lines.isEmpty ? text : null, source: 'manual');
    return Lyrics(lines: lines, plain: lines.isEmpty ? text : '', source: 'manual');
  }

  Future<void> delete(int trackId) => _d.delete('lyrics', where: 'trackId = ?', whereArgs: [trackId]);

  /// Busca en LRCLIB. Devuelve null si no hay internet o no se encontró.
  Future<Lyrics?> fetch(Track t) async {
    if (t.title.startsWith('AUD-') || t.title == 'Sin título') return null; // Sin nombre real no hay qué buscar.
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final artist = t.artist == 'Artista desconocido' ? '' : t.artist;
      Map<String, dynamic>? hit;

      // 1) Coincidencia exacta por nombre, artista y duración.
      if (artist.isNotEmpty) {
        hit = await _getJson(client, Uri.https('lrclib.net', '/api/get', {
          'track_name': t.title,
          'artist_name': artist,
          if (t.album != 'Álbum desconocido') 'album_name': t.album,
          'duration': '${t.duration.inSeconds}',
        })) as Map<String, dynamic>?;
      }

      // 2) Búsqueda libre, escogiendo la de duración más parecida.
      if (hit == null) {
        final results = await _getJson(client, Uri.https('lrclib.net', '/api/search', {
          'track_name': t.title,
          if (artist.isNotEmpty) 'artist_name': artist,
        }));
        if (results is List && results.isNotEmpty) {
          final list = results.cast<Map<String, dynamic>>()
            ..sort((a, b) => _durDiff(a, t).compareTo(_durDiff(b, t)));
          if (_durDiff(list.first, t) <= 5) hit = list.first;
        }
      }
      if (hit == null) return null;

      final synced = (hit['syncedLyrics'] as String?)?.trim();
      final plain = (hit['plainLyrics'] as String?)?.trim();
      if ((synced == null || synced.isEmpty) && (plain == null || plain.isEmpty)) return null;
      await _save(t.id, synced: synced, plain: plain, source: 'lrclib');
      return Lyrics(lines: Lyrics.parseLrc(synced ?? ''), plain: plain ?? '', source: 'lrclib');
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static double _durDiff(Map<String, dynamic> m, Track t) =>
      (((m['duration'] as num?) ?? 0) - t.duration.inSeconds).abs().toDouble();

  Future<Object?> _getJson(HttpClient client, Uri uri) async {
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'Musica/1.2 (https://github.com/GRANOBLE12/onda)');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    return jsonDecode(await res.transform(utf8.decoder).join());
  }
}
