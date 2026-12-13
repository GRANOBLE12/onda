import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/palette.dart';
import '../../core/providers.dart';
import '../../features/library/domain/track.dart';
import 'artwork.dart';
import 'track_actions.dart';
import 'visualizer.dart';

/// Fila de canción. Altura fija (64) para que la lista sea rápida.
class TrackTile extends ConsumerWidget {
  const TrackTile({super.key, required this.track, required this.onTap, this.trailingAction});

  final Track track;
  final VoidCallback onTap;
  final Widget? trailingAction;

  static const extent = 64.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    return StreamBuilder<MediaItem?>(
      stream: player.mediaItem,
      builder: (context, snap) {
        final current = snap.data?.extras?['trackId'] == track.id;
        return Semantics(
          button: true,
          label: '${track.title}, ${track.artist}${current ? ', sonando' : ''}',
          excludeSemantics: true,
          onLongPressHint: 'Más opciones',
          child: InkWell(
            onTap: onTap,
            onLongPress: () => showTrackActions(context, ref, track),
            child: SizedBox(
              height: extent,
              child: Row(
                children: [
                  Artwork(track: track, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                                color: current ? c.accent : c.text)),
                        const SizedBox(height: 2),
                        Text('${track.artist} · ${track.album}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (current)
                    StreamBuilder<PlaybackState>(
                      stream: player.state,
                      builder: (context, s) => PlayingBars(playing: s.data?.playing ?? false),
                    )
                  else
                    Text(formatDuration(track.duration), style: TextStyle(fontSize: 13, color: c.muted)),
                  if (trailingAction != null) trailingAction!,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
