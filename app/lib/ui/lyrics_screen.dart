import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/library/domain/track.dart';
import '../features/lyrics/lyrics_repository.dart';
import 'widgets/track_actions.dart';

/// Letra de la canción que suena, estilo karaoke: la línea actual se resalta
/// y la pantalla avanza sola. Tocar una línea salta a ese momento.
class LyricsScreen extends ConsumerStatefulWidget {
  const LyricsScreen({super.key});

  @override
  ConsumerState<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends ConsumerState<LyricsScreen> {
  int? _trackId;
  Lyrics? _lyrics;
  bool _loading = false;
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  int _lastIndex = -2;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load(Track t, {bool force = false}) async {
    _trackId = t.id;
    final repo = ref.read(lyricsRepoProvider);
    setState(() {
      _loading = true;
      _lyrics = null;
      _lastIndex = -2;
      _keys.clear();
    });
    var l = force ? null : await repo.cached(t.id);
    l ??= await repo.fetch(t);
    if (l == null && force) l = await repo.cached(t.id); // Si no hay internet, se queda la que había.
    if (!mounted) return;
    if (!mounted || _trackId != t.id) return;
    setState(() {
      _lyrics = l;
      _loading = false;
    });
  }

  void _follow(int index) {
    if (index == _lastIndex || index < 0) return;
    _lastIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[index]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.4,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _paste(Track t) async {
    final ctrl = TextEditingController(text: _lyrics?.source == 'manual' ? _lyrics!.plain : '');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pegar letra'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(hintText: 'Pega aquí la letra de la canción'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Guardar')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    final l = await ref.read(lyricsRepoProvider).saveManual(t.id, text);
    if (mounted) setState(() => _lyrics = l);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Letra')),
      body: StreamBuilder<MediaItem?>(
        stream: player.mediaItem,
        builder: (context, snap) {
          final track = player.currentTrack;
          if (track == null) {
            return Center(child: Text('No hay nada sonando.', style: TextStyle(color: c.muted)));
          }
          if (track.id != _trackId && !_loading) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _load(track));
          }
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.text)),
                Text(track.artist, style: TextStyle(color: c.muted)),
              ]),
            ),
            Expanded(child: _body(track)),
            _actions(track),
          ]);
        },
      ),
    );
  }

  Widget _body(Track track) {
    final c = context.onda;
    if (_loading) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: c.accent),
          const SizedBox(height: 12),
          Text('Buscando la letra…', style: TextStyle(color: c.muted)),
        ]),
      );
    }
    final l = _lyrics;
    if (l == null || l.isEmpty) {
      final noName = track.title.startsWith('AUD-') || track.artist == 'Artista desconocido';
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Text(
            noName
                ? 'Esta canción no tiene nombre o artista, así que no se puede buscar su letra.\nCorrígelos con "Editar nombre" o pega la letra a mano.'
                : 'No encontramos la letra (o no hay internet).\nPuedes buscar otra vez o pegarla a mano.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted, height: 1.5),
          ),
        ),
      );
    }
    if (!l.synced) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Text(l.plain, style: TextStyle(fontSize: 18, height: 1.6, color: c.text)),
      );
    }
    final player = ref.read(playerProvider);
    return StreamBuilder<Duration>(
      stream: player.position,
      builder: (context, snap) {
        // Un pequeño adelanto para que la línea se ilumine justo cuando empieza.
        final pos = (snap.data ?? Duration.zero) + const Duration(milliseconds: 250);
        final current = l.indexAt(pos);
        _follow(current);
        return ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 200),
          itemCount: l.lines.length,
          itemBuilder: (context, i) {
            final line = l.lines[i];
            final key = _keys.putIfAbsent(i, GlobalKey.new);
            final isNow = i == current;
            final past = i < current;
            return InkWell(
              key: key,
              borderRadius: BorderRadius.circular(10),
              onTap: () => player.seek(line.time),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 250),
                  style: TextStyle(
                    fontSize: isNow ? 24 : 19,
                    height: 1.35,
                    fontWeight: isNow ? FontWeight.w800 : FontWeight.w600,
                    color: isNow ? c.accent : (past ? c.muted.withValues(alpha: 0.55) : c.text.withValues(alpha: 0.8)),
                  ),
                  child: Text(line.text.isEmpty ? '♪' : line.text),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _actions(Track track) {
    final c = context.onda;
    final source = _lyrics?.source;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (source == 'lrclib')
            Text('Letra de LRCLIB', style: TextStyle(fontSize: 11, color: c.muted.withValues(alpha: 0.7))),
          Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
            TextButton.icon(
              onPressed: _loading ? null : () => _load(track, force: true),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Buscar otra vez'),
            ),
            TextButton.icon(
              onPressed: () => _paste(track),
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('Pegar letra'),
            ),
            TextButton.icon(
              onPressed: () async {
                await editTrackInfo(context, ref, track);
                final updated = ref.read(playerProvider).currentTrack;
                if (updated != null && mounted) _load(updated, force: true);
              },
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Editar nombre'),
            ),
          ]),
        ]),
      ),
    );
  }
}
