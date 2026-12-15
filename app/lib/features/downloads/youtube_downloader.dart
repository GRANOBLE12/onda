import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'backend_resolver.dart';

String _fixUrl(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final u = raw.trim();
  if (u.startsWith('http://') || u.startsWith('https://')) return u;
  if (u.startsWith('//')) return 'https:$u';
  return 'https://$u';
}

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

class ArtistMeta {
  const ArtistMeta({required this.id, required this.name, required this.imageUrl});
  final String id;
  final String name;
  final String imageUrl;
}

class YoutubeDownloader {
  static const _system = MethodChannel('onda/system');

  static String? extractUrl(String text) => RegExp(r'https?://\S+').firstMatch(text)?.group(0);
  static bool isYoutube(String? url) => url != null && VideoId.parseVideoId(url) != null;

  /// androidSdkless: documentado por el paquete como "no requiere PO Token,
  /// mejor compatibilidad, sin 403". androidVr queda de respaldo (ya
  /// verificado que firma enlaces directos).
  /// No se usa `tv`: sus streams vienen con `signatureCipher` en vez de
  /// `url`, y sin un jsSolver (que necesitaría Deno, inviable en Android)
  /// el paquete revienta con "No host specified in URI" en vez de fallar
  /// limpio — además tapa el error real del cliente anterior al ser el
  /// último de la lista.
  static final List<YoutubeApiClient> _clients = [
    YoutubeApiClient.androidSdkless,
    YoutubeApiClient.androidVr,
  ];

  Future<VideoMeta> info(String url) async {
    final yt = YoutubeExplode();
    try {
      return VideoMeta.fromVideo(await yt.videos.get(VideoId(url)));
    } finally {
      yt.close();
    }
  }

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

  Future<({File file, String mime, String ext})> download(
    String videoId,
    void Function(double progress) onProgress, {
    required bool Function() cancelled,
  }) async {
    try {
      return await _downloadConExplode(videoId, onProgress, cancelled: cancelled);
    } on DownloadCancelled {
      rethrow;
    } catch (e) {
      // androidSdkless/androidVr no pudieron (típicamente VideoUnplayableException
      // por bloqueo de bot-check de YouTube). Último recurso: pedirle a nuestro
      // propio servidor (yt-dlp en Render) que resuelva la URL directa.
      return await _downloadConBackend(videoId, onProgress, cancelled: cancelled, errorOriginal: e);
    }
  }

  Future<({File file, String mime, String ext})> _downloadConExplode(
    String videoId,
    void Function(double progress) onProgress, {
    required bool Function() cancelled,
  }) async {
    final yt = YoutubeExplode();
    File? file;
    try {
      final manifest = await yt.videos.streams.getManifest(
        videoId,
        ytClients: _clients,
      );
      final audios = manifest.audioOnly;
      if (audios.isEmpty) throw Exception('Este video no tiene audio disponible.');

      // Prioriza M4A (mp4) para máxima compatibilidad en Android.
      final mp4 = audios.where((s) => s.container == StreamContainer.mp4);
      final audio = (mp4.isNotEmpty ? mp4 : audios).withHighestBitrate();

      final audioUrl = _fixUrl(audio.url.toString());
      if (!audioUrl.startsWith('http://') && !audioUrl.startsWith('https://')) {
        throw Exception('URI sin host: $audioUrl');
      }

      final isMp4 = audio.container == StreamContainer.mp4;
      file = await _nuevoArchivoTemporal(videoId, isMp4 ? 'm4a' : 'webm');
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
      return (file: file, mime: isMp4 ? 'audio/mp4' : 'audio/webm', ext: isMp4 ? 'm4a' : 'webm');
    } catch (e) {
      if (file != null && await file.exists()) await file.delete();
      rethrow;
    } finally {
      yt.close();
    }
  }

  Future<File> _nuevoArchivoTemporal(String videoId, String ext) async {
    String? dir = await _system.invokeMethod<String>('tempDir');
    if (dir == null || dir.trim().isEmpty) {
      dir = Directory.systemTemp.path;
    }
    return File('$dir/$videoId.$ext');
  }

  static const _extensionPorMime = {
    'audio/mp4': 'm4a',
    'audio/webm': 'webm',
    'audio/mpeg': 'mp3',
    'audio/ogg': 'opus',
    'audio/3gpp': '3gp',
  };

  Future<({File file, String mime, String ext})> _downloadConBackend(
    String videoId,
    void Function(double progress) onProgress, {
    required bool Function() cancelled,
    required Object errorOriginal,
  }) async {
    final resultado = await BackendResolver.resolve(videoId);
    if (!resultado.ok || resultado.url == null) {
      throw Exception('No se pudo descargar: ${resultado.error ?? errorOriginal}');
    }

    final mime = resultado.mime ?? 'audio/mp4';
    final ext = _extensionPorMime[mime] ?? 'm4a';
    final file = await _nuevoArchivoTemporal(videoId, ext);

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(resultado.url!));
      final res = await req.close();
      if (res.statusCode != 200) {
        throw Exception('El servidor de YouTube respondió ${res.statusCode} al descargar el audio.');
      }
      final total = res.contentLength;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in res) {
          if (cancelled()) throw DownloadCancelled();
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      return (file: file, mime: mime, ext: ext);
    } catch (e) {
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<int> saveToMusic(File file, {required String artist, required String title, required String mime, required String ext}) async {
    final base = artist.isEmpty ? title : '$artist - $title';
    final name = '${base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim()}.$ext';
    final id = await _system.invokeMethod<num>('saveToMusic', {'path': file.path, 'name': name, 'mime': mime});
    return (id ?? -1).toInt();
  }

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
