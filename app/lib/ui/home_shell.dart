import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/downloads/youtube_downloader.dart';
import 'download_sheet.dart';
import 'library_screen.dart';
import 'playlists_screen.dart';
import 'sound_screen.dart';
import 'widgets/mini_player.dart';
import 'widgets/update_dialog.dart';

/// Estructura principal: tres pestañas y el mini reproductor encima de la barra.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _dialogOpen = false;
  DateTime _lastCheck = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkShared());
    // Busca actualizaciones unos segundos después de abrir, sin frenar el arranque.
    // (El ajuste de batería no se pide solo: está en Sonido › Pantalla apagada, por si hace falta.)
    Future.delayed(const Duration(seconds: 3), _checkUpdates);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static const _system = MethodChannel('onda/system');

  /// ¿Llegó un enlace compartido desde YouTube? Abre la ventana de descarga.
  Future<void> _checkShared() async {
    String? text;
    try {
      text = await _system.invokeMethod<String>('takeSharedText');
    } catch (_) {}
    final url = YoutubeDownloader.extractUrl(text ?? '');
    if (url == null || !mounted || !YoutubeDownloader.isYoutube(url)) return;
    _dialogOpen = true;
    await showDownloadSheet(context, initialUrl: url);
    _dialogOpen = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkShared();
    // Al volver a la app se revisa otra vez (como máximo cada 30 minutos).
    if (state == AppLifecycleState.resumed && DateTime.now().difference(_lastCheck) > const Duration(minutes: 30)) {
      _checkUpdates();
    }
  }

  Future<void> _checkUpdates() async {
    if (_dialogOpen) return;
    _lastCheck = DateTime.now();
    final service = ref.read(updateServiceProvider);
    final info = await service.check();
    if (info == null || !mounted || _dialogOpen) return;
    _dialogOpen = true;
    await showUpdateDialog(context, service, info);
    _dialogOpen = false;
  }

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            LibraryScreen(onOpenSound: () => _go(2)),
            const PlaylistsScreen(),
            const SoundScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: c.bg,
              indicatorColor: c.accentSoft,
              labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
                  fontSize: 12,
                  fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
                  color: s.contains(WidgetState.selected) ? c.accent : c.muted)),
              iconTheme: WidgetStateProperty.resolveWith(
                  (s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.accent : c.muted)),
            ),
            child: NavigationBar(
              height: 68,
              selectedIndex: _tab,
              onDestinationSelected: _go,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music), label: 'Biblioteca'),
                NavigationDestination(icon: Icon(Icons.queue_music_outlined), selectedIcon: Icon(Icons.queue_music), label: 'Listas'),
                NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Ajustes'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
