import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/diagnostics.dart';
import '../core/palette.dart';
import '../core/providers.dart';
import '../features/player/application/player_controller.dart';
import '../features/system/battery_service.dart';
import 'download_sheet.dart';
import 'widgets/update_dialog.dart';

/// Ecualizador, temporizador y apariencia.
class SoundScreen extends ConsumerWidget {
  const SoundScreen({super.key});

  void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [child]),
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    final theme = ref.watch(themeProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Text('Ajustes', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: c.text)),
        const SizedBox(height: 16),
        _Card(child: _EqualizerPanel(eq: player.equalizer)),
        _Group(title: 'Reproducción', rows: [
          _Row(
            icon: Icons.volume_up_outlined,
            title: 'Volumen extra y bajos',
            onTap: () => _open(context, 'Volumen extra y bajos', _Card(child: _PowerPanel(eq: player.equalizer))),
          ),
          _Row(
            icon: Icons.bedtime_outlined,
            title: 'Temporizador',
            onTap: () => _open(context, 'Temporizador', _Card(child: _SleepPanel(timer: player.sleep))),
          ),
          _Row(
            icon: Icons.bluetooth_audio,
            title: 'Bluetooth, carro y batería',
            onTap: () => _open(context, 'Bluetooth, carro y batería', _Card(child: _BackgroundPanel(autoResume: player.autoResume))),
          ),
        ]),
        _Group(title: 'Biblioteca', rows: [
          _Row(icon: Icons.download_rounded, title: 'Descargar música', onTap: () => showDownloadSheet(context)),
          _Row(
            icon: Icons.folder_outlined,
            title: 'Carpetas de música',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FoldersScreen())),
          ),
        ]),
        _Group(title: 'App', rows: [
          _Row(
            icon: Icons.palette_outlined,
            title: 'Apariencia',
            value: theme == OndaThemeId.lima ? 'Lima' : 'Formal',
            onTap: () => ref.read(themeProvider.notifier).set(theme == OndaThemeId.lima ? OndaThemeId.formal : OndaThemeId.lima),
          ),
          _Row(
            icon: Icons.system_update_outlined,
            title: 'Actualizaciones',
            onTap: () => _open(context, 'Actualizaciones', const _UpdatesCard()),
          ),
          _Row(
            icon: Icons.manage_search,
            title: 'Diagnóstico',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
          ),
        ]),
        const SizedBox(height: 40),
        Center(
          child: Text('Propiedad de Andrés Granoble',
              style: TextStyle(fontSize: 11, letterSpacing: 0.3, color: c.muted.withValues(alpha: 0.45))),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Grupo de opciones con título pequeño, como los ajustes del teléfono.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(title.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: c.muted)),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.line)),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 56, color: c.line),
              rows[i],
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.onTap, this.value});
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Icon(icon, size: 22, color: c.accent),
            const SizedBox(width: 18),
            Expanded(child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.text))),
            if (value != null) Text(value!, style: TextStyle(fontSize: 14, color: c.muted)),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: c.muted),
          ]),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: c.line)),
      child: child,
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.icon, required this.text, this.trailing});
  final IconData icon;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Row(children: [
      Icon(icon, size: 20, color: c.accent),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.text))),
      if (trailing != null) trailing!,
    ]);
  }
}

class _EqualizerPanel extends StatelessWidget {
  const _EqualizerPanel({required this.eq});
  final EqualizerController eq;

  Widget _presetChip(BuildContext context, String label, bool on, VoidCallback onTap, {IconData? icon}) {
    final c = context.onda;
    final selected = eq.enabled && on;
    return ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? c.onAccent : c.accent),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: c.accent,
      labelStyle: TextStyle(color: selected ? c.onAccent : c.text),
      backgroundColor: c.bg,
      side: BorderSide(color: selected ? c.accent : c.line),
      shape: const StadiumBorder(),
    );
  }

  String _hz(double hz) => hz >= 1000 ? '${(hz / 1000).toStringAsFixed(hz >= 10000 ? 0 : 1)} kHz' : '${hz.round()} Hz';

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return ListenableBuilder(
      listenable: eq,
      builder: (context, _) {
        final info = eq.displayInfo;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Title(
            icon: Icons.equalizer,
            text: 'Ecualizador',
            trailing: Semantics(
              label: 'Activar ecualizador',
              child: Switch(value: eq.enabled, onChanged: eq.setEnabled),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            !eq.enabled
                ? 'Desactivado. Elige un perfil o mueve una barra.'
                : eq.isCustom
                    ? 'Perfil: Personalizado · arrastra cada barra'
                    : 'Perfil: ${eq.preset.name} · arrastra una barra para personalizar',
            style: TextStyle(fontSize: 13, color: c.muted),
          ),
          ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < info.bands.length; i++)
                    _Band(
                      value: eq.bandValue(i),
                      min: info.minDb,
                      max: info.maxDb,
                      label: _hz(info.bands[i].centerHz),
                      active: eq.enabled,
                      onChanged: (db) => eq.setCustomBand(i, db),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in EqPreset.all) _presetChip(context, p.name, eq.presetId == p.id, () => eq.choose(p)),
            _presetChip(context, 'Personalizado', eq.isCustom, eq.chooseCustom, icon: Icons.tune),
          ]),
          if (eq.enabled && eq.isCustom)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: eq.resetCustom,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Dejar en cero'),
              ),
            ),
        ]);
      },
    );
  }
}

class _Band extends StatelessWidget {
  const _Band({
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.active,
    required this.onChanged,
  });
  final double value;
  final double min;
  final double max;
  final String label;
  final bool active;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final range = (max - min) == 0 ? 1.0 : max - min;
    final frac = ((value - min) / range).clamp(0.0, 1.0);
    final db = value.round();
    String fmt(num v) => '${v > 0 ? '+' : ''}$v';
    return Semantics(
      label: '$label',
      value: '${fmt(db)} decibeles',
      increasedValue: '${fmt((db + 1).clamp(min.round(), max.round()))} decibeles',
      decreasedValue: '${fmt((db - 1).clamp(min.round(), max.round()))} decibeles',
      onIncrease: () => onChanged((db + 1).toDouble()),
      onDecrease: () => onChanged((db - 1).toDouble()),
      child: Column(children: [
        Text(fmt(db), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.text)),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final h = box.maxHeight;
            final mid = h / 2;
            final y = h - frac * h;
            final top = y < mid ? y : mid;
            final barH = (y - mid).abs();
            final color = active ? c.accent : c.line;
            void update(Offset local) {
              final f = 1 - (local.dy / h).clamp(0.0, 1.0);
              final v = min + f * range;
              // Se ajusta a pasos de 0,5 dB y "se pega" al cero.
              final stepped = (v * 2).round() / 2;
              onChanged(stepped.abs() < 0.75 ? 0 : stepped);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => update(d.localPosition),
              onVerticalDragStart: (d) => update(d.localPosition),
              onVerticalDragUpdate: (d) => update(d.localPosition),
              child: Container(
                width: 48,
                decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14)),
                child: Stack(children: [
                  Positioned(left: 6, right: 6, top: mid - 1, height: 2, child: ColoredBox(color: c.line)),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOut,
                    left: 18,
                    width: 12,
                    top: top,
                    height: barH,
                    child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOut,
                    left: 10,
                    top: (y - 14).clamp(0.0, h - 28),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: c.text, border: Border.all(color: color, width: 5)),
                    ),
                  ),
                ]),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 11, color: c.muted)),
      ]),
    );
  }
}

class _SleepPanel extends StatelessWidget {
  const _SleepPanel({required this.timer});
  final SleepTimer timer;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final active = timer.active;
        final text = switch (active) {
          null => 'Sin temporizador. Toca una opción para activarlo.',
          SleepOption.endOfTrack => 'Se detendrá al terminar esta canción.',
          _ => 'La música se detendrá a las ${TimeOfDay.fromDateTime(timer.endsAt!).format(context)}.',
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Title(icon: Icons.bedtime_outlined, text: 'Temporizador para dormir'),
          const SizedBox(height: 12),
          Row(children: [
            for (final o in SleepOption.values)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: o == SleepOption.values.last ? 0 : 8),
                  child: Material(
                    color: active == o ? c.accentSoft : c.bg,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14), side: BorderSide(color: active == o ? c.accent : c.line)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => active == o ? timer.cancel() : timer.start(o),
                      child: SizedBox(
                        height: 48,
                        child: Center(
                          child: Text(o.label,
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600, color: active == o ? c.accent : c.text)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          Text(text, style: TextStyle(fontSize: 13, color: active != null ? c.accent : c.muted)),
        ]);
      },
    );
  }
}


/// Lista de carpetas con música, para mostrar u ocultar cada una.
class FoldersScreen extends ConsumerWidget {
  const FoldersScreen({super.key});

  static String nameOf(String folder) {
    final f = folder.toLowerCase();
    if (f.contains('whatsapp chat')) {
      final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
      return parts.isEmpty ? 'Chat exportado de WhatsApp' : parts.last;
    }
    if (f.contains('whatsapp')) return 'WhatsApp (música compartida)';
    if (f.contains('telegram')) return 'Telegram';
    if (folder.isEmpty) return 'Memoria principal';
    final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? folder : parts.last;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final lib = ref.watch(libraryProvider);
    final folders = lib.folders;
    return Scaffold(
      appBar: AppBar(title: const Text('Carpetas de música')),
      body: folders.isEmpty
          ? Center(child: Text('No se encontraron carpetas con música.', style: TextStyle(color: c.muted)))
          : ListView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Text(
                    'Las notas de voz, grabaciones y tonos ya se ocultan solos. Apaga cualquier carpeta que no quieras ver.',
                    style: TextStyle(color: c.muted, height: 1.4),
                  ),
                ),
                for (final f in folders)
                  SwitchListTile(
                    value: !lib.hiddenFolders.contains(f.key),
                    onChanged: (v) => ref.read(libraryProvider.notifier).setFolderVisible(f.key, v),
                    title: Text(nameOf(f.key), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                    subtitle: Text('${f.value} canciones · ${f.key.isEmpty ? '/' : f.key}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
                  ),
              ],
            ),
    );
  }
}


class _UpdatesCard extends ConsumerStatefulWidget {
  const _UpdatesCard();

  @override
  ConsumerState<_UpdatesCard> createState() => _UpdatesCardState();
}

class _UpdatesCardState extends ConsumerState<_UpdatesCard> {
  String _version = '';
  bool _checking = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    ref.read(updateServiceProvider).currentVersion().then((v) {
      if (mounted) setState(() => _version = v.name);
    }).catchError((Object _) {});
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    final service = ref.read(updateServiceProvider);
    final info = await service.check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _status = info == null ? 'Tienes la versión más reciente (o no hay internet).' : null;
    });
    if (info != null) await showUpdateDialog(context, service, info);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Title(icon: Icons.system_update_outlined, text: 'Actualizaciones'),
        const SizedBox(height: 4),
        Text(_version.isEmpty ? 'Música' : 'Versión instalada: $_version', style: TextStyle(fontSize: 13, color: c.muted)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _checking ? null : _check,
          icon: _checking
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent))
              : const Icon(Icons.refresh),
          label: Text(_checking ? 'Buscando…' : 'Buscar actualizaciones'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: c.text, side: BorderSide(color: c.line)),
        ),
        if (_status != null) ...[
          const SizedBox(height: 8),
          Text(_status!, style: TextStyle(fontSize: 13, color: c.muted)),
        ],
      ]),
    );
  }
}


/// Volumen extra y refuerzo de bajos, pensados para la moto o el carro.
class _PowerPanel extends StatelessWidget {
  const _PowerPanel({required this.eq});
  final EqualizerController eq;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return ListenableBuilder(
      listenable: eq,
      builder: (context, _) {
        final db = eq.loudnessDb;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Title(icon: Icons.volume_up_outlined, text: 'Potencia'),
          const SizedBox(height: 12),
          Row(children: [
            Text('Volumen extra', style: TextStyle(color: c.text, fontWeight: FontWeight.w500)),
            const Spacer(),
            Text(db <= 0 ? 'Normal' : '+${db.toStringAsFixed(0)} dB',
                style: TextStyle(color: db > 0 ? c.accent : c.muted, fontWeight: FontWeight.w600)),
          ]),
          Slider(
            value: db,
            max: EqualizerController.maxLoudnessDb,
            divisions: EqualizerController.maxLoudnessDb.toInt(),
            label: db <= 0 ? 'Normal' : '+${db.toStringAsFixed(0)} dB',
            semanticFormatterCallback: (v) => v <= 0 ? 'Volumen normal' : 'Más ${v.toStringAsFixed(0)} decibeles',
            onChanged: eq.setLoudness,
          ),
          if (db >= 7)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('A volumen muy alto el sonido puede distorsionar. Cuida tus oídos.',
                  style: TextStyle(fontSize: 12, color: c.muted)),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: eq.bassBoost,
            onChanged: eq.setBassBoost,
            title: Text('Refuerzo de bajos', style: TextStyle(color: c.text, fontWeight: FontWeight.w500)),
            subtitle: Text('Se suma a cualquier perfil del ecualizador', style: TextStyle(color: c.muted, fontSize: 12)),
          ),
        ]);
      },
    );
  }
}

/// Segundo plano: batería y retomar al reconectar el casco o el carro.
class _BackgroundPanel extends ConsumerStatefulWidget {
  const _BackgroundPanel({required this.autoResume});
  final AutoResume autoResume;

  @override
  ConsumerState<_BackgroundPanel> createState() => _BackgroundPanelState();
}

class _BackgroundPanelState extends ConsumerState<_BackgroundPanel> with WidgetsBindingObserver {
  bool? _unrestricted;
  String _tip = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh(); // Al volver de los ajustes.
  }

  Future<void> _refresh() async {
    final b = ref.read(batteryServiceProvider);
    final ok = await b.isUnrestricted();
    final tip = BatteryService.extraTipFor(await b.manufacturer());
    if (mounted) setState(() {
      _unrestricted = ok;
      _tip = tip;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final ok = _unrestricted ?? true;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Title(icon: Icons.battery_charging_full_outlined, text: 'Pantalla apagada'),
      const SizedBox(height: 8),
      Row(children: [
        Icon(ok ? Icons.check_circle : Icons.warning_amber_rounded, size: 18, color: ok ? c.accent : const Color(0xFFFF8A5B)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(ok ? 'Sin restricciones de batería: la música no se corta.' : 'Android podría cortar la música con la pantalla apagada.',
              style: TextStyle(color: c.text, fontSize: 13)),
        ),
      ]),
      if (!ok) ...[
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () => ref.read(batteryServiceProvider).requestUnrestricted(),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('Permitir sin restricciones'),
        ),
      ],
      const SizedBox(height: 8),
      Text(_tip, style: TextStyle(color: c.muted, fontSize: 12, height: 1.4)),
      TextButton(
        onPressed: () => ref.read(batteryServiceProvider).openAppSettings(),
        child: const Text('Abrir ajustes de la app'),
      ),
      const Divider(),
      ListenableBuilder(
        listenable: widget.autoResume,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: widget.autoResume.enabled,
          onChanged: widget.autoResume.setEnabled,
          title: Text('Seguir al reconectar', style: TextStyle(color: c.text, fontWeight: FontWeight.w500)),
          subtitle: Text('Si se desconecta el casco, audífono o carro, la música sigue sola al volver a conectarse.',
              style: TextStyle(color: c.muted, fontSize: 12)),
        ),
      ),
    ]);
  }
}


/// Lista de eventos de audio: qué pausó la música y cuándo.
class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({super.key});

  String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnóstico'),
        actions: [
          IconButton(
            tooltip: 'Copiar todo',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: diag.asText()));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiado. Pégalo en el chat.')));
            },
          ),
          IconButton(tooltip: 'Borrar', icon: const Icon(Icons.delete_outline), onPressed: diag.clear),
        ],
      ),
      body: ListenableBuilder(
        listenable: diag,
        builder: (context, _) {
          final list = diag.entries;
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text('Todavía no hay eventos.\nCuando la música se pause sola, vuelve aquí y copia la lista.',
                    textAlign: TextAlign.center, style: TextStyle(color: c.muted, height: 1.5)),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, __) => Divider(color: c.line, height: 1),
            itemBuilder: (context, i) {
              final e = list[i];
              final important = e.text.startsWith('Pausa') || e.text.startsWith('Interrupción') || e.text.startsWith('Android avisó');
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_time(e.time), style: TextStyle(fontSize: 12, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(e.text,
                        style: TextStyle(fontSize: 13, height: 1.35, color: important ? c.accent : c.text)),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
