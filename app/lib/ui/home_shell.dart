import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/system/battery_service.dart';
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
    // Primero el ajuste de batería (solo una vez); después, las actualizaciones.
    Future.delayed(const Duration(milliseconds: 1500), () async {
      await _askBatteryOnce();
      await _checkUpdates();
    });
  }

  Future<void> _askBatteryOnce() async {
    final prefs = ref.read(prefsProvider);
    if (prefs.getBool('battery_asked') ?? false) return;
    final battery = ref.read(batteryServiceProvider);
    if (await battery.isUnrestricted() || !mounted || _dialogOpen) return;
    await prefs.setBool('battery_asked', true);
    final tip = BatteryService.extraTipFor(await battery.manufacturer());
    if (!mounted) return;
    _dialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final c = ctx.onda;
        return AlertDialog(
          icon: Icon(Icons.battery_charging_full, color: c.accent, size: 32),
          title: const Text('Que la música no se corte'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Para que siga sonando con la pantalla apagada, permite que Música funcione sin restricciones de batería.',
                style: TextStyle(color: c.text, height: 1.4)),
            const SizedBox(height: 10),
            Text(tip, style: TextStyle(color: c.muted, fontSize: 13, height: 1.4)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ahora no')),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                battery.requestUnrestricted();
              },
              child: const Text('Permitir'),
            ),
          ],
        );
      },
    );
    _dialogOpen = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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
                NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Sonido'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
