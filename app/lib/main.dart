import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/diagnostics.dart';
import 'core/local_db.dart';
import 'core/palette.dart';
import 'core/providers.dart';
import 'features/library/data/track_repository_impl.dart';
import 'features/lyrics/lyrics_repository.dart';
import 'features/player/application/onda_audio_handler.dart';
import 'features/player/application/player_controller.dart';
import 'features/player/data/just_audio_engine.dart';
import 'features/playlists/data/playlist_repository.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final prefs = await SharedPreferences.getInstance();
  DiagnosticsLog.instance.attach(prefs);
  final db = await LocalDb.open();
  final tracks = TrackRepositoryImpl(db, MediaStoreSource());
  final lists = PlaylistRepository(db);
  final holder = LibraryHolder();
  final engine = JustAudioEngine();

  final handler = await AudioService.init(
    builder: () => OndaAudioHandler(engine, () => holder.tracks, lists, prefs),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.agran.onda.audio',
      androidNotificationChannelName: 'Reproducción de música',
      // En pausa el servicio sigue activo: así HiOS (Tecno) o MIUI no cierran la app
      // y puede retomar al reconectar el casco. Se cierra con el botón de detener.
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      androidNotificationIcon: 'drawable/ic_stat_musica',
    ),
  );

  final player = PlayerController(handler, engine, prefs);

  // Pausa al desconectar el Bluetooth o los audífonos, y retoma al reconectar.
  await JustAudioEngine.configureSession(
    onBecomingNoisy: player.autoResume.onDisconnected,
    onHeadsetConnected: player.autoResume.onConnected,
    onInterruption: player.autoResume.onInterruption,
  );

  runApp(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      trackRepoProvider.overrideWithValue(tracks),
      playlistRepoProvider.overrideWithValue(lists),
      lyricsRepoProvider.overrideWithValue(LyricsRepository(db)),
      libraryHolderProvider.overrideWithValue(holder),
      playerProvider.overrideWithValue(player),
    ],
    child: const OndaApp(),
  ));
}

class OndaApp extends ConsumerWidget {
  const OndaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = OndaColors.of(ref.watch(themeProvider));
    return MaterialApp(
      title: 'Música',
      debugShowCheckedModeBanner: false,
      theme: buildOndaTheme(colors),
      home: const HomeShell(),
    );
  }
}
