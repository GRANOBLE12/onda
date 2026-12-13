import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/palette.dart';
import '../../core/providers.dart';
import '../player_screen.dart';
import 'artwork.dart';

/// Barra inferior con la canción actual.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    return StreamBuilder<MediaItem?>(
      stream: player.mediaItem,
      builder: (context, snap) {
        final item = snap.data;
        if (item == null) return const SizedBox.shrink();
        final track = player.currentTrack;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Material(
            color: c.surfaceHigh,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(PlayerScreen.route()),
              child: SizedBox(
                height: 64,
                child: Stack(
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 10),
                        Artwork(track: track, size: 44, radius: 10),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text)),
                              Text(item.artist ?? '',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                            ],
                          ),
                        ),
                        StreamBuilder<PlaybackState>(
                          stream: player.state,
                          builder: (context, s) {
                            final playing = s.data?.playing ?? false;
                            return IconButton(
                              tooltip: playing ? 'Pausar' : 'Reproducir',
                              iconSize: 28,
                              style: IconButton.styleFrom(backgroundColor: c.text, foregroundColor: c.bg, minimumSize: const Size(44, 44)),
                              onPressed: player.toggle,
                              icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Siguiente',
                          onPressed: player.next,
                          icon: Icon(Icons.skip_next_rounded, color: c.text),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _Progress(duration: item.duration),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Progress extends ConsumerWidget {
  const _Progress({required this.duration});
  final Duration? duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    return StreamBuilder<Duration>(
      stream: ref.watch(playerProvider).position,
      builder: (context, snap) {
        final total = duration?.inMilliseconds ?? 0;
        final v = total <= 0 ? 0.0 : ((snap.data?.inMilliseconds ?? 0) / total).clamp(0.0, 1.0);
        return ExcludeSemantics(
          child: LinearProgressIndicator(value: v, minHeight: 3, color: c.accent, backgroundColor: Colors.transparent),
        );
      },
    );
  }
}
