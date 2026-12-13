import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/library/domain/track.dart';
import '../features/library/domain/track_repository.dart';
import '../features/player/application/player_controller.dart';
import '../features/playlists/data/playlist_repository.dart';
import 'palette.dart';

// Inyección de dependencias: se crean en main() y se entregan por aquí.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());
final trackRepoProvider = Provider<TrackRepository>((ref) => throw UnimplementedError());
final playlistRepoProvider = Provider<PlaylistRepository>((ref) => throw UnimplementedError());
final playerProvider = Provider<PlayerController>((ref) => throw UnimplementedError());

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
  const LibraryState({this.tracks = const [], this.loading = true, this.permissionDenied = false, this.error});

  final List<Track> tracks;
  final bool loading;
  final bool permissionDenied;
  final String? error;

  LibraryState copyWith({List<Track>? tracks, bool? loading, bool? permissionDenied, String? error}) => LibraryState(
        tracks: tracks ?? this.tracks,
        loading: loading ?? this.loading,
        permissionDenied: permissionDenied ?? this.permissionDenied,
        error: error,
      );
}

class LibraryNotifier extends Notifier<LibraryState> {
  bool _restored = false;

  @override
  LibraryState build() {
    Future.microtask(load);
    return const LibraryState();
  }

  void _publish(List<Track> tracks) {
    ref.read(libraryHolderProvider).tracks = tracks;
    state = state.copyWith(tracks: tracks, loading: false, permissionDenied: false);
    if (!_restored && tracks.isNotEmpty) {
      _restored = true;
      ref.read(playerProvider).handler.restore();
    }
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
