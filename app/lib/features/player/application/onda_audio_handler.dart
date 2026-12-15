import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/diagnostics.dart';
import '../../library/domain/track.dart';
import '../../playlists/data/playlist_repository.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_mode.dart';

typedef TrackSource = List<Track> Function();

/// Patrón Command: el botón del audífono, el timón del carro, la notificación,
/// Android Auto y la pantalla de la app mandan sus órdenes a este único lugar.
class OndaAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  OndaAudioHandler(this._engine, this._library, this._lists, this._prefs) {
    _engine.snapshots.listen(_broadcast);
    _engine.currentIndexStream.listen(_onIndex);
    _saver = Timer.periodic(const Duration(seconds: 5), (_) => _savePosition());
  }

  final AudioEngine _engine;
  final TrackSource _library;
  final PlaylistRepository _lists;
  final SharedPreferences _prefs;
  late final Timer _saver;

  List<Track> _tracks = const [];
  final Map<String, List<Track>> _contexts = {};

  static const _kTrack = 'last_track_id';
  static const _kPos = 'last_position_ms';
  static const _kShuffle = 'shuffle';
  static const _kRepeat = 'repeat';

  List<Track> get tracks => _tracks;

  Track? get currentTrack {
    final i = _engine.currentIndex;
    return (i != null && i >= 0 && i < _tracks.length) ? _tracks[i] : null;
  }

  static MediaItem toMediaItem(Track t, {String? id}) => MediaItem(
        id: id ?? t.uri,
        title: t.title,
        artist: t.artist,
        album: t.album,
        duration: t.duration,
        artUri: t.albumId > 0 ? Uri.parse('content://media/external/audio/albumart/${t.albumId}') : null,
        extras: {'trackId': t.id},
      );

  Future<void> playTracks(List<Track> tracks, int index,
      {Duration position = Duration.zero, bool autoplay = true}) async {
    if (tracks.isEmpty) return;
    final safeIndex = index.clamp(0, tracks.length - 1);
    _tracks = List.unmodifiable(tracks);
    queue.add([for (final t in _tracks) toMediaItem(t)]);
    mediaItem.add(toMediaItem(_tracks[safeIndex]));
    await _engine.load(_tracks, index: safeIndex, position: position);
    if (autoplay) await play();
  }

  /// Retoma la última canción y el segundo exacto, sin reproducir.
  Future<void> restore() async {
    final lib = _library();
    final id = _prefs.getInt(_kTrack);
    if (lib.isEmpty || id == null) return;
    final idx = lib.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    await playTracks(lib, idx, position: Duration(milliseconds: _prefs.getInt(_kPos) ?? 0), autoplay: false);
    if (_prefs.getBool(_kShuffle) ?? false) await setShuffleMode(AudioServiceShuffleMode.all);
    final rep = RepeatKind.values[(_prefs.getInt(_kRepeat) ?? 0).clamp(0, RepeatKind.values.length - 1)];
    await setRepeatKind(rep);
  }

  /// Una canción cambió de nombre: se actualiza en la cola, la notificación y el carro.
  void refreshTrack(Track edited) {
    final i = _tracks.indexWhere((t) => t.id == edited.id);
    if (i < 0) return;
    _tracks = List.unmodifiable([for (final t in _tracks) t.id == edited.id ? edited : t]);
    queue.add([for (final t in _tracks) toMediaItem(t)]);
    if (currentTrack?.id == edited.id) mediaItem.add(toMediaItem(edited));
  }

  void _onIndex(int? i) {
    if (i == null || i < 0 || i >= _tracks.length) return;
    final t = _tracks[i];
    mediaItem.add(toMediaItem(t));
    unawaited(_lists.addRecent(t.id));
    unawaited(_savePosition());
  }

  Future<void> _savePosition() async {
    final t = currentTrack;
    if (t == null) return;
    await _prefs.setInt(_kTrack, t.id);
    await _prefs.setInt(_kPos, _engine.position.inMilliseconds);
  }

  void _broadcast(EngineSnapshot s) {
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        s.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (s.processing) {
        EngineProcessing.idle => AudioProcessingState.idle,
        EngineProcessing.loading => AudioProcessingState.loading,
        EngineProcessing.buffering => AudioProcessingState.buffering,
        EngineProcessing.ready => AudioProcessingState.ready,
        EngineProcessing.completed => AudioProcessingState.completed,
      },
      playing: s.playing,
      updatePosition: s.position,
      bufferedPosition: s.buffered,
      speed: 1.0,
      queueIndex: s.index,
    ));
  }

  // ---- Comandos ----

  /// Quién pidió la próxima pausa (si no se dice, vino de un botón externo).
  String? nextPauseReason;

  /// Muchos radios de carro mandan "pausa" o "play/pausa" solos al conectarse o
  /// cuando empieza a sonar el celular. Esas órdenes se ignoran por unos segundos,
  /// como hace Spotify. Las pausas de la propia app nunca se ignoran.
  DateTime _ignoreExternalPauseUntil = DateTime.fromMillisecondsSinceEpoch(0);

  void guardExternalPause(Duration d) {
    final until = DateTime.now().add(d);
    if (until.isAfter(_ignoreExternalPauseUntil)) _ignoreExternalPauseUntil = until;
  }

  bool get inExternalGuard => DateTime.now().isBefore(_ignoreExternalPauseUntil);

  /// Si la persona toca pausa dos veces seguidas, la segunda sí cuenta.
  DateTime? _lastIgnoredPause;

  bool _shouldIgnoreExternal(String what) {
    if (!_engine.playing || !inExternalGuard) return false;
    final now = DateTime.now();
    final last = _lastIgnoredPause;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      diag.add('$what repetido: se tomó como un toque real');
      _lastIgnoredPause = null;
      return false;
    }
    _lastIgnoredPause = now;
    diag.add('Se ignoró: $what automático del carro/audífono (recién conectado o recién empezó)');
    return true;
  }

  @override
  Future<void> play() {
    guardExternalPause(const Duration(seconds: 4));
    return _engine.play();
  }

  @override
  Future<void> pause() async {
    final external = nextPauseReason == null;
    final reason = nextPauseReason ?? 'botón del carro, audífono o notificación';
    nextPauseReason = null;
    if (external && _shouldIgnoreExternal('pausa')) return;
    if (_engine.playing) diag.add('Pausa: $reason');
    await _engine.pause();
    await _savePosition();
  }

  @override
  Future<void> stop() async {
    // Algunos radios mandan "detener" al conectarse o al cambiar de emisora.
    if (_shouldIgnoreExternal('detener')) return;
    diag.add('Detenido (botón detener)');
    await _engine.pause();
    await _savePosition();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _engine.seek(position);

  @override
  Future<void> skipToNext() => _engine.next();

  @override
  Future<void> skipToPrevious() => _engine.previous();

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    await _engine.seek(Duration.zero, index: index);
    await play();
  }



  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final on = shuffleMode != AudioServiceShuffleMode.none;
    await _engine.setShuffle(on);
    await _prefs.setBool(_kShuffle, on);
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) => setRepeatKind(switch (repeatMode) {
        AudioServiceRepeatMode.none => RepeatKind.off,
        AudioServiceRepeatMode.one => RepeatKind.one,
        _ => RepeatKind.all,
      });

  Future<void> setRepeatKind(RepeatKind kind) async {
    await _engine.setRepeat(kind);
    await _prefs.setInt(_kRepeat, kind.index);
    playbackState.add(playbackState.value.copyWith(
      repeatMode: switch (kind) {
        RepeatKind.off => AudioServiceRepeatMode.none,
        RepeatKind.all => AudioServiceRepeatMode.all,
        RepeatKind.one => AudioServiceRepeatMode.one,
      },
    ));
  }

  RepeatKind get repeatKind => switch (playbackState.value.repeatMode) {
        AudioServiceRepeatMode.none => RepeatKind.off,
        AudioServiceRepeatMode.one => RepeatKind.one,
        _ => RepeatKind.all,
      };

  // ---- Android Auto: menú de navegación en la pantalla del carro ----
  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    final lib = _library();
    final byId = {for (final t in lib) t.id: t};
    List<Track> resolve(List<int> ids) => [for (final id in ids) if (byId[id] != null) byId[id]!];

    switch (parentMediaId) {
      case AudioService.browsableRootId:
        return const [
          MediaItem(id: 'all', title: 'Biblioteca', playable: false),
          MediaItem(id: 'fav', title: 'Favoritas', playable: false),
          MediaItem(id: AudioService.recentRootId, title: 'Recientes', playable: false),
          MediaItem(id: 'lists', title: 'Mis listas', playable: false),
        ];
      case AudioService.recentRootId:
        return _items(AudioService.recentRootId, resolve(await _lists.recentIds()));
      case 'all':
        return _items('all', lib.take(500).toList());
      case 'fav':
        return _items('fav', resolve(await _lists.favoritesOrdered()));
      case 'lists':
        final ls = await _lists.playlists();
        return [for (final p in ls) MediaItem(id: 'pl:${p.id}', title: p.name, playable: false)];
    }
    if (parentMediaId.startsWith('pl:')) {
      final id = int.tryParse(parentMediaId.substring(3));
      if (id != null) return _items(parentMediaId, resolve(await _lists.playlistTrackIds(id)));
    }
    return const [];
  }

  List<MediaItem> _items(String parent, List<Track> ts) {
    _contexts[parent] = ts;
    return [for (final t in ts) toMediaItem(t, id: '$parent|${t.id}')];
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    final sep = mediaId.lastIndexOf('|');
    final parent = sep > 0 ? mediaId.substring(0, sep) : 'all';
    final id = int.tryParse(sep > 0 ? mediaId.substring(sep + 1) : mediaId);
    final ctx = _contexts[parent] ?? _library();
    final idx = ctx.indexWhere((t) => t.id == id);
    if (idx >= 0) await playTracks(ctx, idx);
  }

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    final q = query.toLowerCase().trim();
    final lib = _library();
    final found = q.isEmpty
        ? lib
        : lib.where((t) => t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q)).toList();
    if (found.isNotEmpty) await playTracks(found, 0);
  }

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    final q = query.toLowerCase().trim();
    final hits = _library()
        .where((t) => t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q))
        .take(50)
        .toList();
    return _items('search', hits);
  }

  Future<void> disposeHandler() async {
    _saver.cancel();
    await _engine.dispose();
  }
}
