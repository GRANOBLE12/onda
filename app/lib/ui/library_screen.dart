import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/library/domain/track.dart';
import 'group_screen.dart';
import 'widgets/artwork.dart';
import 'widgets/track_tile.dart';

enum _View { songs, albums, artists }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, required this.onOpenSound});
  final VoidCallback onOpenSound;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _query = '';
  _View _view = _View.songs;

  List<Track> _filter(List<Track> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where((t) =>
            t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q) || t.album.toLowerCase().contains(q))
        .toList();
  }

  Map<String, List<Track>> _group(List<Track> ts, String Function(Track) key) {
    final m = <String, List<Track>>{};
    for (final t in ts) {
      (m[key(t)] ??= []).add(t);
    }
    final keys = m.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {for (final k in keys) k: m[k]!};
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final lib = ref.watch(libraryProvider);
    final player = ref.watch(playerProvider);
    final tracks = _filter(lib.tracks);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          sliver: SliverList.list(children: [
            Row(
              children: [
                Expanded(
                  child: Text('Tu música',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: c.text)),
                ),
                if (lib.loading)
                  SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent)),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Canciones, artistas o álbumes',
                prefixIcon: Icon(Icons.search, color: c.muted),
                isDense: true,
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                _chip('Canciones', _View.songs),
                _chip('Álbumes', _View.albums),
                _chip('Artistas', _View.artists),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: _action(Icons.shuffle, 'Aleatorio', () => player.shuffleAll(lib.tracks)),
              ),
              const SizedBox(width: 10),
              Expanded(child: _action(Icons.bedtime_outlined, 'Temporizador', widget.onOpenSound)),
            ]),
            const SizedBox(height: 8),
          ]),
        ),
        if (lib.permissionDenied && lib.tracks.isEmpty)
          SliverFillRemaining(hasScrollBody: false, child: _PermissionMessage(onRetry: () => ref.read(libraryProvider.notifier).load()))
        else if (!lib.loading && lib.tracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _Empty(text: lib.error ?? 'No encontramos música en este teléfono.\nCopia canciones MP3 o M4A y vuelve a abrir la app.'),
          )
        else if (_view == _View.songs)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            sliver: SliverFixedExtentList.builder(
              itemExtent: TrackTile.extent,
              itemCount: tracks.length,
              itemBuilder: (context, i) => TrackTile(track: tracks[i], onTap: () => player.playList(tracks, i)),
            ),
          )
        else
          _groupList(tracks),
      ],
    );
  }

  Widget _groupList(List<Track> tracks) {
    final c = context.onda;
    final albums = _view == _View.albums;
    final groups = _group(tracks, albums ? (t) => t.album : (t) => t.artist);
    final keys = groups.keys.toList();
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      sliver: SliverFixedExtentList.builder(
        itemExtent: 72,
        itemCount: keys.length,
        itemBuilder: (context, i) {
          final list = groups[keys[i]]!;
          final sub = albums ? '${list.first.artist} · ${list.length} canciones' : '${list.length} canciones';
          return InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => GroupScreen(title: keys[i], subtitle: sub, tracks: list),
            )),
            child: Row(children: [
              Artwork(track: list.first, size: 56, radius: albums ? 14 : 28, circle: !albums),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(keys[i], maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.muted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: c.muted),
            ]),
          );
        },
      ),
    );
  }

  Widget _chip(String label, _View v) {
    final c = context.onda;
    final on = _view == v;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        onSelected: (_) => setState(() => _view = v),
        labelStyle: TextStyle(color: on ? c.onAccent : c.text, fontWeight: on ? FontWeight.w600 : FontWeight.w400),
        selectedColor: c.accent,
        backgroundColor: c.bg,
        side: BorderSide(color: on ? c.accent : c.line),
        shape: const StadiumBorder(),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) {
    final c = context.onda;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: c.accent, size: 20),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(color: c.text, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _PermissionMessage extends StatelessWidget {
  const _PermissionMessage({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.music_off_outlined, size: 48, color: c.muted),
        const SizedBox(height: 16),
        Text('Música necesita permiso para leer las canciones del teléfono.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: c.text)),
        const SizedBox(height: 20),
        FilledButton(onPressed: onRetry, child: const Text('Dar permiso')),
        TextButton(onPressed: openAppSettings, child: const Text('Abrir ajustes del teléfono')),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: context.onda.muted, height: 1.4)),
        ),
      );
}
