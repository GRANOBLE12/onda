import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/palette.dart';
import '../../core/providers.dart';
import '../../features/library/domain/track.dart';
import '../sound_screen.dart';

/// Menú al mantener presionada una canción.
Future<void> showTrackActions(BuildContext context, WidgetRef ref, Track track) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final c = ctx.onda;
      final fav = ref.read(favoritesProvider).contains(track.id);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
              subtitle: Text(track.artist, style: TextStyle(color: c.muted)),
            ),
            ListTile(
              leading: Icon(fav ? Icons.favorite : Icons.favorite_border, color: c.accent),
              title: Text(fav ? 'Quitar de favoritas' : 'Agregar a favoritas'),
              onTap: () {
                ref.read(favoritesProvider.notifier).toggle(track.id);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: Icon(Icons.edit_outlined, color: c.accent),
              title: const Text('Editar nombre y artista'),
              onTap: () {
                Navigator.pop(ctx);
                editTrackInfo(context, ref, track);
              },
            ),
            ListTile(
              leading: Icon(Icons.folder_off_outlined, color: c.accent),
              title: const Text('Ocultar esta carpeta'),
              subtitle: Text(FoldersScreen.nameOf(track.folder),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted)),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(libraryProvider.notifier).setFolderVisible(track.folder, false);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Carpeta oculta: ${FoldersScreen.nameOf(track.folder)}'),
                    action: SnackBarAction(
                      label: 'Deshacer',
                      onPressed: () => ref.read(libraryProvider.notifier).setFolderVisible(track.folder, true),
                    ),
                  ));
                }
              },
            ),
            ListTile(
              leading: Icon(Icons.playlist_add, color: c.accent),
              title: const Text('Agregar a una lista'),
              onTap: () {
                Navigator.pop(ctx);
                pickPlaylistFor(context, ref, track);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

Future<void> pickPlaylistFor(BuildContext context, WidgetRef ref, Track track) async {
  final lists = ref.read(playlistsProvider);
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final c = ctx.onda;
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: Icon(Icons.add, color: c.accent),
              title: const Text('Nueva lista'),
              onTap: () async {
                Navigator.pop(ctx);
                final name = await askName(context, title: 'Nueva lista');
                if (name == null) return;
                final id = await ref.read(playlistsProvider.notifier).create(name);
                await ref.read(playlistsProvider.notifier).add(id, track.id);
                if (context.mounted) _toast(context, 'Agregada a "$name"');
              },
            ),
            for (final p in lists)
              ListTile(
                leading: Icon(Icons.queue_music, color: c.muted),
                title: Text(p.name),
                subtitle: Text('${p.count} canciones', style: TextStyle(color: c.muted)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(playlistsProvider.notifier).add(p.id, track.id);
                  if (context.mounted) _toast(context, 'Agregada a "${p.name}"');
                },
              ),
          ],
        ),
      );
    },
  );
}

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));

Future<String?> askName(BuildContext context, {required String title, String initial = ''}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Nombre de la lista'),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim().isEmpty ? null : ctrl.text.trim()),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}


/// Formulario para corregir título, artista y álbum (útil con los "AUD-2026…" de WhatsApp).
Future<void> editTrackInfo(BuildContext context, WidgetRef ref, Track track) async {
  final title = TextEditingController(text: track.title);
  final artist = TextEditingController(text: track.artist == 'Artista desconocido' ? '' : track.artist);
  final album = TextEditingController(text: track.album == 'Álbum desconocido' ? '' : track.album);
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Editar canción'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre de la canción'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: artist,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Artista'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: album,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Álbum (opcional)'),
          ),
          const SizedBox(height: 10),
          Text('Con el nombre y artista correctos la app encuentra la letra.',
              style: TextStyle(fontSize: 12, color: ctx.onda.muted)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
      ],
    ),
  );
  if (saved != true) return;
  await ref.read(libraryProvider.notifier).editTrack(track, title: title.text, artist: artist.text, album: album.text);
  if (context.mounted) _toast(context, 'Canción actualizada');
}
