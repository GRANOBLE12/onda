import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/library/domain/track.dart';
import '../features/library/domain/track_repository.dart';
import '../features/lyrics/lyrics_repository.dart';
import '../features/player/application/player_controller.dart';
import '../features/playlists/data/playlist_repository.dart';
import '../features/system/battery_service.dart';
import '../features/updates/update_service.dart';
import 'palette.dart';

// Inyección de dependencias: se crean en main() y se entregan por aquí.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());
final trackRepoProvider = Provider<TrackRepository>((ref) => throw UnimplementedError());
final playlistRepoProvider = Provider<PlaylistRepository>((ref) => throw UnimplementedError());
final lyricsRepoProvider = Provider<LyricsRepository>((ref) => throw UnimplementedError());
final playerProvider = Provider<PlayerController>((ref) => throw UnimplementedError());
final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());
final batteryServiceProvider = Provider<BatteryService>((ref) => BatteryService());

/// Lista de canciones en memoria, compartida con el reproductor y Android Auto.
class LibraryHolder {
  List<Track> tracks = const [];
}

final libraryHolderProvider = Provider<LibraryHolder>((ref) => throw UnimplementedError());

// ---- Tema ----
class ThemeNotifier extends Notifier<OndaThemeId> {
  @override
  OndaThemeId build() {
    final saved = ref.read(prefsProvider).getString('theme');
    return saved == 'formal' ? OndaThemeId.formal : OndaThemeId.lima;
  }

  Future<void> set(OndaThemeId id) async {
    state = id;
    await ref.read(prefsProvider).setString('theme', id.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, OndaThemeId>(ThemeNotifier.new);

// ---- Biblioteca ----
class LibraryState {
  const LibraryState({
    this.tracks = const [],
    this.all = const [],
    this.hiddenFolders = const {},
    this.loading = true,
    this.permissionDenied = false,
    this.error,
  });

  /// Canciones visibles (sin las carpetas ocultas).
  final List<Track> tracks;

  /// Todas las canciones encontradas, para la pantalla de carpetas.
  final List<Track> all;
  final Set<String> hiddenFolders;
  final bool loading;
  final bool permissionDenied;
  final String? error;

  LibraryState copyWith({
    List<Track>? tracks,
    List<Track>? all,
    Set<String>? hiddenFolders,
    bool? loading,
    bool? permissionDenied,
    String? error,
  }) =>
      LibraryState(
        tracks: tracks ?? this.tracks,
        all: all ?? this.all,
        hiddenFolders: hiddenFolders ?? this.hiddenFolders,
        loading: loading ?? this.loading,
        permissionDenied: permissionDenied ?? this.permissionDenied,
        error: error,
      );

  /// Carpetas con su número de canciones, ordenadas por cantidad.
  List<MapEntry<String, int>> get folders {
    final m = <String, int>{};
    for (final t in all) {
      m[t.folder] = (m[t.folder] ?? 0) + 1;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }
}

class LibraryNotifier extends Notifier<LibraryState> {
  bool _restored = false;

  @override
  LibraryState build() {
    Future.microtask(load);
    return const LibraryState();
  }

  static const _kHidden = 'hidden_folders';

  Set<String> _hidden() => (ref.read(prefsProvider).getStringList(_kHidden) ?? const <String>[]).toSet();

  void _publish(List<Track> all) {
    final hidden = _hidden();
    final tracks = all.where((t) => !hidden.contains(t.folder)).toList(growable: false);
    ref.read(libraryHolderProvider).tracks = tracks;
    state = state.copyWith(tracks: tracks, all: all, hiddenFolders: hidden, loading: false, permissionDenied: false);
    if (!_restored && tracks.isNotEmpty) {
      _restored = true;
      ref.read(playerProvider).handler.restore();
    }
  }

  /// Guarda el nombre corregido y actualiza la lista al instante.
  Future<Track> editTrack(Track track, {required String title, required String artist, required String album}) async {
    final edited = await ref.read(trackRepoProvider).saveEdit(track, title: title, artist: artist, album: album);
    final all = [for (final t in state.all) t.id == edited.id ? edited : t]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    _publish(all);
    ref.read(playerProvider).handler.refreshTrack(edited);
    return edited;
  }

  /// Muestra u oculta una carpeta en la biblioteca.
  Future<void> setFolderVisible(String folder, bool visible) async {
    final hidden = _hidden();
    visible ? hidden.remove(folder) : hidden.add(folder);
    await ref.read(prefsProvider).setStringList(_kHidden, hidden.toList());
    _publish(state.all);
  }

  Future<void> load() async {
    final repo = ref.read(trackRepoProvider);
    // 1) Lo guardado aparece al instante.
    final cached = await repo.cached();
    if (cached.isNotEmpty) _publish(cached);

    // 2) Permiso para leer la música.
    if (!await ensureAudioPermission()) {
      state = state.copyWith(loading: false, permissionDenied: true);
      return;
    }

    // 3) Escaneo actualizado en segundo plano (hilo nativo).
    try {
      _publish(await repo.scan());
    } catch (_) {
      state = state.copyWith(loading: false, error: 'No se pudo leer la música del teléfono.');
    }
  }
}

final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(LibraryNotifier.new);

/// Pide el permiso correcto según la versión de Android
/// (READ_MEDIA_AUDIO en Android 13+, almacenamiento en versiones anteriores).
Future<bool> ensureAudioPermission() async {
  final statuses = await [Permission.audio, Permission.storage].request();
  final ok = statuses.values.any((s) => s.isGranted || s.isLimited);
  if (ok && await Permission.notification.isDenied) {
    await Permission.notification.request();
  }
  return ok;
}

// ---- Favoritas y listas ----
class FavoritesNotifier extends Notifier<Set<int>> {
  @override
  Set<int> build() {
    Future.microtask(() async => state = await ref.read(playlistRepoProvider).favoriteIds());
    return const {};
  }

  Future<void> toggle(int trackId) async {
    final added = await ref.read(playlistRepoProvider).toggleFavorite(trackId);
    state = added ? {...state, trackId} : ({...state}..remove(trackId));
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, Set<int>>(FavoritesNotifier.new);

class PlaylistsNotifier extends Notifier<List<Playlist>> {
  @override
  List<Playlist> build() {
    Future.microtask(refresh);
    return const [];
  }

  Future<void> refresh() async => state = await ref.read(playlistRepoProvider).playlists();

  Future<int> create(String name) async {
    final id = await ref.read(playlistRepoProvider).createPlaylist(name);
    await refresh();
    return id;
  }

  Future<void> rename(int id, String name) async {
    await ref.read(playlistRepoProvider).renamePlaylist(id, name);
    await refresh();
  }

  Future<void> delete(int id) async {
    await ref.read(playlistRepoProvider).deletePlaylist(id);
    await refresh();
  }

  Future<void> add(int playlistId, int trackId) async {
    await ref.read(playlistRepoProvider).addToPlaylist(playlistId, trackId);
    await refresh();
  }

  Future<void> remove(int playlistId, int trackId) async {
    await ref.read(playlistRepoProvider).removeFromPlaylist(playlistId, trackId);
    await refresh();
  }
}

final playlistsProvider = NotifierProvider<PlaylistsNotifier, List<Playlist>>(PlaylistsNotifier.new);
