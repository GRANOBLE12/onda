import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/library/domain/track.dart';
import 'widgets/mini_player.dart';
import 'widgets/track_tile.dart';

/// Lista de canciones de un álbum, artista, favoritas, recientes o lista propia.
class GroupScreen extends ConsumerWidget {
  const GroupScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    this.onRemove,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final List<Track> tracks;
  final void Function(Track)? onRemove;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final player = ref.watch(playerProvider);
    return Scaffold(
      appBar: AppBar(actions: actions),
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            sliver: SliverList.list(children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: c.text)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(color: c.muted)),
              const SizedBox(height: 16),
              Row(children: [
                FilledButton.icon(
                  onPressed: tracks.isEmpty ? null : () => player.playList(tracks, 0),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Reproducir'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: tracks.isEmpty ? null : () => player.shuffleAll(tracks),
                  icon: const Icon(Icons.shuffle),
                  label: const Text('Aleatorio'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: c.text, side: BorderSide(color: c.line)),
                ),
              ]),
            ]),
          ),
          if (tracks.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Todavía no hay canciones aquí.', style: TextStyle(color: c.muted))),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 24),
              sliver: SliverFixedExtentList.builder(
                itemExtent: TrackTile.extent,
                itemCount: tracks.length,
                itemBuilder: (context, i) => TrackTile(
                  track: tracks[i],
                  onTap: () => player.playList(tracks, i),
                  trailingAction: onRemove == null
                      ? const SizedBox(width: 12)
                      : IconButton(
                          tooltip: 'Quitar de la lista',
                          onPressed: () => onRemove!(tracks[i]),
                          icon: Icon(Icons.remove_circle_outline, color: c.muted),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
