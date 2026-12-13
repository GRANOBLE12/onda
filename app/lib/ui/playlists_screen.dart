import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/palette.dart';
import '../core/providers.dart';
import '../features/library/domain/track.dart';
import '../features/playlists/data/playlist_repository.dart';
import 'group_screen.dart';
import 'widgets/track_actions.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  List<Track> _resolve(WidgetRef ref, Iterable<int> ids) {
    final byId = {for (final t in ref.read(libraryProvider).tracks) t.id: t};
    return [for (final id in ids) if (byId[id] != null) byId[id]!];
  }

  Future<void> _openFavorites(BuildContext context, WidgetRef ref) async {
    final ids = await ref.read(playlistRepoProvider).favoritesOrdered();
    if (!context.mounted) return;
    final ts = _resolve(ref, ids);
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => GroupScreen(title: 'Favoritas', subtitle: '${ts.length} canciones', tracks: ts)));
  }

  Future<void> _openRecents(BuildContext context, WidgetRef ref) async {
    final ids = await ref.read(playlistRepoProvider).recentIds();
    if (!context.mounted) return;
    final ts = _resolve(ref, ids);
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => GroupScreen(title: 'Recientes', subtitle: 'Lo último que sonó', tracks: ts)));
  }

  Future<void> _openPlaylist(BuildContext context, WidgetRef ref, Playlist p) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PlaylistPage(playlist: p)));
    await ref.read(playlistsProvider.notifier).refresh();
  }

  Future<void> _playlistMenu(BuildContext context, WidgetRef ref, Playlist p) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Cambiar nombre'),
            onTap: () async {
              Navigator.pop(ctx);
              final name = await askName(context, title: 'Cambiar nombre', initial: p.name);
              if (name != null) await ref.read(playlistsProvider.notifier).rename(p.id, name);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Borrar lista'),
            subtitle: const Text('Las canciones no se borran del teléfono'),
            onTap: () async {
              Navigator.pop(ctx);
              await ref.read(playlistsProvider.notifier).delete(p.id);
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final lists = ref.watch(playlistsProvider);
    final favCount = ref.watch(favoritesProvider).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Row(children: [
          Expanded(child: Text('Listas', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: c.text))),
          FilledButton.icon(
            onPressed: () async {
              final name = await askName(context, title: 'Nueva lista');
              if (name != null) await ref.read(playlistsProvider.notifier).create(name);
            },
            icon: const Icon(Icons.add),
            label: const Text('Nueva'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          ),
        ]),
        const SizedBox(height: 16),
        Material(
          color: c.accentSoft,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: c.accent.withValues(alpha: 0.35))),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _openFavorites(context, ref),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(16)),
                  child: Icon(Icons.favorite, color: c.onAccent, size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Favoritas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: c.text)),
                    Text('$favCount canciones', style: TextStyle(color: c.muted)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: c.accent),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: _IconTile(icon: Icons.history),
          title: Text('Recientes', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          subtitle: Text('Lo último que sonó', style: TextStyle(color: c.muted)),
          onTap: () => _openRecents(context, ref),
        ),
        const SizedBox(height: 8),
        Text('Mis listas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: c.text)),
        const SizedBox(height: 4),
        if (lists.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text('Crea tu primera lista con el botón "Nueva", o mantén presionada una canción para agregarla.',
                style: TextStyle(color: c.muted, height: 1.4)),
          ),
        for (final p in lists)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _IconTile(icon: Icons.queue_music),
            title: Text(p.name, style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
            subtitle: Text('${p.count} canciones', style: TextStyle(color: c.muted)),
            trailing: IconButton(
              tooltip: 'Opciones de ${p.name}',
              onPressed: () => _playlistMenu(context, ref, p),
              icon: Icon(Icons.more_vert, color: c.muted),
            ),
            onTap: () => _openPlaylist(context, ref, p),
          ),
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
      child: Icon(icon, color: c.accent),
    );
  }
}

class _PlaylistPage extends ConsumerStatefulWidget {
  const _PlaylistPage({required this.playlist});
  final Playlist playlist;

  @override
  ConsumerState<_PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends ConsumerState<_PlaylistPage> {
  List<Track> _tracks = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final ids = await ref.read(playlistRepoProvider).playlistTrackIds(widget.playlist.id);
    final byId = {for (final t in ref.read(libraryProvider).tracks) t.id: t};
    if (mounted) setState(() => _tracks = [for (final id in ids) if (byId[id] != null) byId[id]!]);
  }

  Future<void> _addSongs() async {
    final all = ref.read(libraryProvider).tracks;
    final picked = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SongPicker(all: all, already: _tracks.map((t) => t.id).toSet()),
    );
    if (picked == null || picked.isEmpty) return;
    for (final id in picked) {
      await ref.read(playlistsProvider.notifier).add(widget.playlist.id, id);
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return GroupScreen(
      title: widget.playlist.name,
      subtitle: '${_tracks.length} canciones',
      tracks: _tracks,
      actions: [
        IconButton(tooltip: 'Agregar canciones', onPressed: _addSongs, icon: const Icon(Icons.playlist_add)),
      ],
      onRemove: (t) async {
        await ref.read(playlistsProvider.notifier).remove(widget.playlist.id, t.id);
        await _reload();
      },
    );
  }
}

class _SongPicker extends StatefulWidget {
  const _SongPicker({required this.all, required this.already});
  final List<Track> all;
  final Set<int> already;

  @override
  State<_SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<_SongPicker> {
  final _picked = <int>{};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final q = _q.toLowerCase();
    final list = widget.all
        .where((t) => !widget.already.contains(t.id))
        .where((t) => q.isEmpty || t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q))
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(hintText: 'Buscar canciones', prefixIcon: Icon(Icons.search, color: c.muted), isDense: true),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, _picked),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              child: Text(_picked.isEmpty ? 'Listo' : 'Agregar ${_picked.length}'),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            controller: scroll,
            itemExtent: 60,
            itemCount: list.length,
            itemBuilder: (context, i) {
              final t = list[i];
              return CheckboxListTile(
                value: _picked.contains(t.id),
                onChanged: (v) => setState(() => v == true ? _picked.add(t.id) : _picked.remove(t.id)),
                title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(t.artist, maxLines: 1, style: TextStyle(color: c.muted)),
                activeColor: c.accent,
                checkColor: c.onAccent,
              );
            },
          ),
        ),
      ]),
    );
  }
}
