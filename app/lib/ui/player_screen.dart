import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/player/application/player_controller.dart';
import '../features/player/domain/playback_mode.dart';
import 'lyrics_screen.dart';
import 'sound_screen.dart';
import 'widgets/artwork.dart';
import 'widgets/visualizer.dart';

class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key});

  static Route<void> route() => PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => const PlayerScreen(),
        transitionsBuilder: (_, a, __, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<MediaItem?>(
          stream: player.mediaItem,
          builder: (context, itemSnap) {
            final item = itemSnap.data;
            final track = player.currentTrack;
            return StreamBuilder<PlaybackState>(
              stream: player.state,
              builder: (context, stateSnap) {
                final st = stateSnap.data ?? player.stateNow;
                final playing = st.playing;
                final fav = track != null && ref.watch(favoritesProvider).contains(track.id);
                return LayoutBuilder(builder: (context, box) {
                  final disc = (box.maxWidth - 72).clamp(200.0, 320.0).toDouble();
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _TopBar(),
                          const SizedBox(height: 8),
                          _Disc(size: disc, playing: playing, child: Artwork(track: track, size: disc * 0.56, circle: true)),
                          const SizedBox(height: 18),
                          Visualizer(playing: playing, bars: 28, height: 40),
                          const SizedBox(height: 18),
                          Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(item?.title ?? 'Nada sonando',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: c.text)),
                                const SizedBox(height: 4),
                                Text([item?.artist, item?.album].whereType<String>().join(' · '),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: c.muted)),
                              ]),
                            ),
                            IconButton(
                              tooltip: fav ? 'Quitar de favoritas' : 'Agregar a favoritas',
                              isSelected: fav,
                              onPressed: track == null ? null : () => ref.read(favoritesProvider.notifier).toggle(track.id),
                              style: IconButton.styleFrom(backgroundColor: c.surface, minimumSize: const Size(48, 48)),
                              icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? c.accent : c.text),
                            ),
                          ]),
                          const SizedBox(height: 10),
                          _SeekBar(player: player, duration: item?.duration),
                          const SizedBox(height: 6),
                          _Controls(player: player, state: st),
                          const SizedBox(height: 14),
                          Row(children: [
                            Expanded(child: _SleepButton(player: player)),
                            const SizedBox(width: 10),
                            IconButton(
                              tooltip: 'Ecualizador',
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => Scaffold(appBar: AppBar(), body: const SoundScreen()),
                              )),
                              style: IconButton.styleFrom(
                                backgroundColor: c.surface,
                                minimumSize: const Size(48, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.line)),
                              ),
                              icon: Icon(Icons.equalizer, color: c.text),
                            ),
                            const SizedBox(width: 10),
                            IconButton(
                              tooltip: 'Cola de reproducción',
                              onPressed: () => _showQueue(context, ref),
                              style: IconButton.styleFrom(
                                backgroundColor: c.surface,
                                minimumSize: const Size(48, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.line)),
                              ),
                              icon: Icon(Icons.queue_music, color: c.text),
                            ),
                          ]),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  );
                });
              },
            );
          },
        ),
      ),
    );
  }

  void _showQueue(BuildContext context, WidgetRef ref) {
    final player = ref.read(playerProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final c = ctx.onda;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (ctx, scroll) => StreamBuilder<List<MediaItem>>(
            stream: player.queue,
            builder: (ctx, snap) {
              final q = snap.data ?? const <MediaItem>[];
              final current = player.stateNow.queueIndex;
              return ListView.builder(
                controller: scroll,
                itemExtent: 60,
                itemCount: q.length,
                itemBuilder: (ctx, i) => ListTile(
                  title: Text(q[i].title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: i == current ? c.accent : c.text, fontWeight: i == current ? FontWeight.w700 : FontWeight.w400)),
                  subtitle: Text(q[i].artist ?? '', maxLines: 1, style: TextStyle(color: c.muted)),
                  trailing: i == current ? Icon(Icons.graphic_eq, color: c.accent) : null,
                  onTap: () {
                    player.jumpTo(i);
                    Navigator.pop(ctx);
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        IconButton(
          tooltip: 'Cerrar reproductor',
          onPressed: () => Navigator.pop(context),
          style: IconButton.styleFrom(backgroundColor: c.surface, minimumSize: const Size(48, 48)),
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: c.text),
        ),
        Expanded(
          child: Column(children: [
            Text('REPRODUCIENDO', style: TextStyle(fontSize: 11, letterSpacing: 1, color: c.muted)),
            Text('Música', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text)),
          ]),
        ),
        IconButton(
          tooltip: 'Ver letra',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LyricsScreen())),
          style: IconButton.styleFrom(backgroundColor: c.surface, minimumSize: const Size(48, 48)),
          icon: Icon(Icons.lyrics_outlined, color: c.text),
        ),
      ]),
    );
  }
}

/// Disco que gira mientras suena, con un halo que pulsa.
class _Disc extends StatefulWidget {
  const _Disc({required this.size, required this.playing, required this.child});
  final double size;
  final bool playing;
  final Widget child;

  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final AnimationController _halo = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  void _sync() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (widget.playing && !reduce) {
      if (!_spin.isAnimating) _spin.repeat();
      if (!_halo.isAnimating) _halo.repeat(reverse: true);
    } else {
      _spin.stop();
      _halo.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Disc oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _spin.dispose();
    _halo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final s = widget.size;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: s + 28,
          height: s + 28,
          child: Stack(alignment: Alignment.center, children: [
            FadeTransition(
              opacity: Tween(begin: 0.55, end: 0.12).animate(_halo),
              child: ScaleTransition(
                scale: Tween(begin: 1.0, end: 1.06).animate(_halo),
                child: Container(
                  width: s + 24,
                  height: s + 24,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.accent, width: 2)),
                ),
              ),
            ),
            RotationTransition(
              turns: _spin,
              child: Container(
                width: s,
                height: s,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface),
                child: Stack(alignment: Alignment.center, children: [
                  for (final inset in [0.04, 0.09, 0.14, 0.19])
                    Container(
                      width: s * (1 - inset * 2),
                      height: s * (1 - inset * 2),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.line)),
                    ),
                  widget.child,
                  Container(
                    width: s * 0.07,
                    height: s * 0.07,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: c.bg, border: Border.all(color: c.accent, width: 4)),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.player, required this.duration});
  final PlayerController player;
  final Duration? duration;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return StreamBuilder<Duration>(
      stream: widget.player.position,
      builder: (context, snap) {
        final total = widget.duration ?? Duration.zero;
        final max = total.inMilliseconds <= 0 ? 1.0 : total.inMilliseconds.toDouble();
        final pos = (_drag ?? (snap.data ?? Duration.zero).inMilliseconds.toDouble()).clamp(0.0, max);
        return Column(children: [
          Slider(
            value: pos,
            max: max,
            semanticFormatterCallback: (v) => formatDuration(Duration(milliseconds: v.round())),
            onChanged: (v) => setState(() => _drag = v),
            onChangeEnd: (v) {
              widget.player.seek(Duration(milliseconds: v.round()));
              setState(() => _drag = null);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(formatDuration(Duration(milliseconds: pos.round())), style: TextStyle(fontSize: 12, color: c.muted)),
              Text(formatDuration(total), style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
          ),
        ]);
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.player, required this.state});
  final PlayerController player;
  final PlaybackState state;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final shuffle = state.shuffleMode != AudioServiceShuffleMode.none;
    final repeat = player.repeat;
    final loading = state.processingState == AudioProcessingState.loading ||
        state.processingState == AudioProcessingState.buffering;
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      IconButton(
        tooltip: shuffle ? 'Aleatorio: activado' : 'Aleatorio: desactivado',
        isSelected: shuffle,
        onPressed: player.toggleShuffle,
        iconSize: 26,
        icon: Icon(Icons.shuffle, color: shuffle ? c.accent : c.muted),
      ),
      IconButton(
        tooltip: 'Anterior',
        onPressed: player.previous,
        iconSize: 38,
        icon: Icon(Icons.skip_previous_rounded, color: c.text),
      ),
      SizedBox(
        width: 80,
        height: 80,
        child: IconButton(
          tooltip: state.playing ? 'Pausar' : 'Reproducir',
          onPressed: player.toggle,
          style: IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
          iconSize: 40,
          icon: loading
              ? SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: c.onAccent))
              : Icon(state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
      ),
      IconButton(
        tooltip: 'Siguiente',
        onPressed: player.next,
        iconSize: 38,
        icon: Icon(Icons.skip_next_rounded, color: c.text),
      ),
      IconButton(
        tooltip: repeat.label,
        isSelected: repeat.kind != RepeatKind.off,
        onPressed: player.cycleRepeat,
        iconSize: 26,
        icon: Icon(repeat.kind == RepeatKind.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            color: repeat.kind == RepeatKind.off ? c.muted : c.accent),
      ),
    ]);
  }
}

class _SleepButton extends StatelessWidget {
  const _SleepButton({required this.player});
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return ListenableBuilder(
      listenable: player.sleep,
      builder: (context, _) {
        final active = player.sleep.active;
        return Material(
          color: active != null ? c.accentSoft : c.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: BorderSide(color: active != null ? c.accent : c.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final o in SleepOption.values)
                    ListTile(
                      title: Text(o.label),
                      trailing: active == o ? Icon(Icons.check, color: c.accent) : null,
                      onTap: () {
                        player.sleep.start(o);
                        Navigator.pop(ctx);
                      },
                    ),
                  if (active != null)
                    ListTile(
                      title: const Text('Desactivar temporizador'),
                      onTap: () {
                        player.sleep.cancel();
                        Navigator.pop(ctx);
                      },
                    ),
                ]),
              ),
            ),
            child: SizedBox(
              height: 48,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.bedtime_outlined, size: 18, color: active != null ? c.accent : c.text),
                const SizedBox(width: 8),
                Text(active == null ? 'Temporizador' : 'Se apaga: ${active.label}',
                    style: TextStyle(color: active != null ? c.accent : c.text, fontWeight: FontWeight.w600, fontSize: 13)),
              ]),
            ),
          ),
        );
      },
    );
  }
}
