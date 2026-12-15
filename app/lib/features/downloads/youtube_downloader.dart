import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Asegura que una URL tenga protocolo y host válidos.
String _fixUrl(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final u = raw.trim();
  if (u.startsWith('http://') || u.startsWith('https://')) return u;
  if (u.startsWith('//')) return 'https:$u';
  return 'https://$u';
}

/// Datos del video antes de descargar.
class VideoMeta {
  const VideoMeta({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.thumbnailUrl,
    this.channel = '',
  });

  final String id;
  final String title;
  final String artist;
  final Duration? duration;
  final String thumbnailUrl;

  /// Canal de YouTube, para mostrar en los resultados de búsqueda.
  final String channel;

  static VideoMeta fromVideo(Video v) {
    final (artist, title) = YoutubeDownloader.splitArtistTitle(v.title, v.author);
    return VideoMeta(
      id: v.id.value,
      title: title,
      artist: artist,
      duration: v.duration,
      thumbnailUrl: _fixUrl(v.thumbnails.mediumResUrl),
      channel: v.author,
    );
  }
}

class DownloadCancelled implements Exception {}

/// Artista (canal de YouTube) encontrado al buscar.
class ArtistMeta {
  const ArtistMeta({required this.id, required this.name, required this.imageUrl});
  final String id;
  final String name;
  final String imageUrl;
}

/// Módulo de descargas, separado del reproductor. Solo para uso personal.
class YoutubeDownloader {
  static const _system = MethodChannel('onda/system');

  /// Saca el primer enlace de un texto compartido ("Mira esto https://youtu.be/…").
  static String? extractUrl(String text) => RegExp(r'https?://\S+').firstMatch(text)?.group(0);

  static bool isYoutube(String? url) => url != null && VideoId.parseVideoId(url) != null;

  /// Clientes compatibles con tu versión actual de youtube_explode_dart.
  static const _clients = [
    YoutubeApiClient.androidSdkless,
    YoutubeApiClient.androidVr,
    YoutubeApiClient.android,
  ];

  Future<VideoMeta> info(String url) async {
    final yt = YoutubeExplode();
    try {
      return VideoMeta.fromVideo(await yt.videos.get(VideoId(url)));
    } finally {
      yt.close();
    }
  }

  /// Busca artistas (canales). Pone primero los canales oficiales de música ("- Topic").
  Future<List<ArtistMeta>> searchArtists(String query) async {
    final yt = YoutubeExplode();
    try {
      final r = await yt.search.searchContent(query, filter: TypeFilters.channel);
      final list = r.whereType<SearchChannel>().map((ch) {
        final thumbs = ch.thumbnails;
        var img = thumbs.isEmpty ? '' : thumbs.last.url.toString();
        img = _fixUrl(img);
        return ArtistMeta(id: ch.id.value, name: ch.name, imageUrl: img);
      }).toList();
      bool topic(ArtistMeta a) => a.name.toLowerCase().endsWith('- topic');
      list.sort((a, b) => (topic(b) ? 1 : 0) - (topic(a) ? 1 : 0));
      return list.take(10).toList();
    } finally {
      yt.close();
    }
  }

  /// Canciones subidas por un artista (las más recientes primero).
  Future<List<VideoMeta>> artistSongs(String channelId) async {
    final yt = YoutubeExplode();
    try {
      final videos = await yt.channels.getUploads(ChannelId(channelId)).take(60).toList();
      return videos
          .where((v) => v.duration == null || (v.duration! > const Duration(seconds: 60) && v.duration! <= const Duration(minutes: 20)))
          .take(40)
          .map(VideoMeta.fromVideo)
          .toList();
    } finally {
      yt.close();
    }
  }

  /// Busca canciones por nombre. Quita transmisiones en vivo y videos de más de 20 minutos.
  Future<List<VideoMeta>> search(String query) async {
    final yt = YoutubeExplode();
    try {
      final results = await yt.search.search(query);
      return results
          .where((v) => v.duration != null && v.duration! > Duration.zero && v.duration! <= const Duration(minutes: 20))
          .take(15)
          .map(VideoMeta.fromVideo)
          .toList();
    } finally {
      yt.close();
    }
  }

  /// Descarga solo el audio y devuelve el archivo temporal.
  /// Prueba automáticamente varios clientes de YouTube si alguno falla.
  Future<({File file, String mime, String ext})> download(
    String videoId,
    void Function(double progress) onProgress, {
    required bool Function() cancelled,
  }) async {
    final yt = YoutubeExplode();
    Object? lastError;

    for (final client in _clients) {
      File? file;
      try {
        final manifest = await yt.videos.streams.getManifest(
          videoId,
          ytClients: [client],
        );
        final audios = manifest.audioOnly;
        if (audios.isEmpty) throw Exception('Este video no tiene audio disponible.');

        // M4A primero: lo abre cualquier reproductor y Android lo reconoce como música.
        final mp4 = audios.where((s) => s.container == StreamContainer.mp4);
        final audio = (mp4.isNotEmpty ? mp4 : audios).withHighestBitrate();

        // Validar que la URL del stream tenga host válido antes de descargar.
        final audioUrl = _fixUrl(audio.url.toString());
        if (!audioUrl.startsWith('http://') && !audioUrl.startsWith('https://')) {
          throw Exception('URI sin host: $audioUrl');
        }

        final isMp4 = audio.container == StreamContainer.mp4;

        String? dir = await _system.invokeMethod<String>('tempDir');
        if (dir == null || dir.trim().isEmpty) {
          dir = Directory.systemTemp.path;
        }

        file = File('$dir/$videoId.${isMp4 ? 'm4a' : 'webm'}');
        final sink = file.openWrite();
        final total = audio.size.totalBytes;
        var received = 0;
        try {
          await for (final chunk in yt.videos.streams.get(audio)) {
            if (cancelled()) throw DownloadCancelled();
            sink.add(chunk);
            received += chunk.length;
            if (total > 0) onProgress(received / total);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        yt.close();
        return (file: file, mime: isMp4 ? 'audio/mp4' : 'audio/webm', ext: isMp4 ? 'm4a' : 'webm');
      } catch (e) {
        if (file != null && await file.exists()) await file.delete();
        if (e is DownloadCancelled) {
          yt.close();
          rethrow;
        }
        lastError = e;
        // Continúa con el siguiente cliente
      }
    }

    yt.close();
    throw lastError ?? Exception('No se pudo descargar esta canción.');
  }

  /// Guarda el audio en la carpeta Música/Musica del teléfono y devuelve su id en Android.
  Future<int> saveToMusic(File file, {required String artist, required String title, required String mime, required String ext}) async {
    final base = artist.isEmpty ? title : '$artist - $title';
    final name = '${base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim()}.$ext';
    final id = await _system.invokeMethod<num>('saveToMusic', {'path': file.path, 'name': name, 'mime': mime});
    return (id ?? -1).toInt();
  }

  /// "Artista - Canción (Video Oficial)" → ("Artista", "Canción").
  static (String, String) splitArtistTitle(String rawTitle, String channel) {
    var title = rawTitle
        .replaceAll(
            RegExp(
                r'\s*[\(\[][^\)\]]*(official|oficial|video|audio|lyric|letra|visualizer|visualiser|hd|4k|remaster)[^\)\]]*[\)\]]',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*\|.*$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    var artist = channel
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .replaceAll(RegExp(r'VEVO$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*(Official|Oficial)$', caseSensitive: false), '')
        .trim();
    final dash = RegExp(r'\s[-–—]\s').firstMatch(title);
    if (dash != null) {
      artist = title.substring(0, dash.start).trim();
      title = title.substring(dash.end).trim();
    }
    title = title.replaceAll(RegExp(r'^["“]|["”]$'), '').trim();
    return (artist, title.isEmpty ? rawTitle : title);
  }
}
