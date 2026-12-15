import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/diagnostics.dart';
import '../core/palette.dart';
import '../core/providers.dart';
import '../features/downloads/youtube_downloader.dart';

/// Ventana de descarga. No tiene botón en la app: se abre al compartir un enlace
/// de YouTube con "Descargar con Música" o manteniendo presionado "Tu música".
Future<void> showDownloadSheet(BuildContext context, {String? initialUrl}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Se usa el contexto de la ventana (no el de afuera) para que suba con el teclado.
    builder: (sheetContext) => AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
      child: SingleChildScrollView(child: _DownloadSheet(initialUrl: initialUrl)),
    ),
  );
}

enum _Step { input, loading, artists, results, ready, downloading, saving, done, error }

class _DownloadSheet extends ConsumerStatefulWidget {
  const _DownloadSheet({this.initialUrl});
  final String? initialUrl;

  @override
  ConsumerState<_DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends ConsumerState<_DownloadSheet> {
  final _downloader = YoutubeDownloader();
  final _url = TextEditingController();
  final _title = TextEditingController();
  final _artist = TextEditingController();
  _Step _step = _Step.input;
  VideoMeta? _meta;
  List<VideoMeta> _results = const [];
  List<ArtistMeta> _artists = const [];
  bool _byArtist = false;
  String _resultsTitle = '';
  double _progress = 0;
  String _error = '';
  bool _cancel = false;

  @override
  void initState() {
    super.initState();
    final u = widget.initialUrl;
    if (u != null) {
      _url.text = u;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _cancel = true;
    _url.dispose();
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final url = YoutubeDownloader.extractUrl(data?.text ?? '');
    if (url != null) {
      _url.text = url;
      await _lookup();
    }
  }

  /// Si escribiste un enlace, lo abre; si escribiste un nombre, busca.
  Future<void> _lookup() async {
    final text = _url.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    final url = YoutubeDownloader.extractUrl(text);
    if (url == null) return _byArtist ? _searchArtists(text) : _search(text);
    if (!YoutubeDownloader.isYoutube(url)) {
      setState(() {
        _step = _Step.error;
        _error = 'Ese enlace no es de un video de YouTube.';
      });
      return;
    }
    setState(() => _step = _Step.loading);
    try {
      final meta = await _downloader.info(url);
      if (!mounted) return;
      _title.text = meta.title;
      _artist.text = meta.artist;
      setState(() {
        _meta = meta;
        _step = _Step.ready;
      });
    } catch (e) {
      if (mounted) _fail('No se pudo leer el video. Revisa el enlace o tu conexión.', e);
    }
  }

  void _fail(String message, Object error) {
    diag.add('Descarga: $error');
    final detail = error.toString().split('\n').first;
    setState(() {
      _step = _Step.error;
      _error = '$message\n\nDetalle: ${detail.length > 160 ? '${detail.substring(0, 160)}…' : detail}';
    });
  }

  Future<void> _searchArtists(String query) async {
    setState(() => _step = _Step.loading);
    try {
      final r = await _downloader.searchArtists(query);
      if (!mounted) return;
      if (r.isEmpty) {
        setState(() {
          _step = _Step.error;
          _error = 'No encontré artistas con "$query".';
        });
        return;
      }
      setState(() {
        _artists = r;
        _step = _Step.artists;
      });
    } catch (e) {
      if (mounted) _fail('No se pudo buscar. Revisa tu conexión e inténtalo otra vez.', e);
    }
  }

  Future<void> _openArtist(ArtistMeta a) async {
    setState(() => _step = _Step.loading);
    try {
      final r = await _downloader.artistSongs(a.id);
      if (!mounted) return;
      setState(() {
        _results = r;
        _resultsTitle = a.name.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '');
        _step = _Step.results;
      });
    } catch (e) {
      if (mounted) _fail('No se pudieron cargar las canciones de ${a.name}.', e);
    }
  }

  Future<void> _search(String query) async {
    setState(() => _step = _Step.loading);
    try {
      final r = await _downloader.search(query);
      _resultsTitle = 'Resultados para "$query"';
      if (!mounted) return;
      if (r.isEmpty) {
        setState(() {
          _step = _Step.error;
          _error = 'No encontré nada con "$query". Prueba con el artista y el nombre.';
        });
        return;
      }
      setState(() {
        _results = r;
        _step = _Step.results;
      });
    } catch (e) {
      if (mounted) _fail('No se pudo buscar. Revisa tu conexión e inténtalo otra vez.', e);
    }
  }

  void _pick(VideoMeta m) {
    _title.text = m.title;
    _artist.text = m.artist;
    setState(() {
      _meta = m;
      _step = _Step.ready;
    });
  }

  Future<void> _download() async {
    final meta = _meta;
    if (meta == null) return;
    // Android 7 a 9 piden permiso para guardar en la carpeta Música.
    if (Platform.isAndroid && !(await Permission.storage.isGranted)) {
      await Permission.storage.request();
    }
    setState(() {
      _step = _Step.downloading;
      _progress = 0;
      _cancel = false;
    });
    try {
      final r = await _downloader.download(meta.id, (p) {
        if (mounted) setState(() => _progress = p);
      }, cancelled: () => _cancel);
      if (!mounted) return;
      setState(() => _step = _Step.saving);
      final id = await _downloader.saveToMusic(r.file,
          artist: _artist.text.trim(), title: _title.text.trim(), mime: r.mime, ext: r.ext);
      if (id > 0) {
        await ref.read(trackRepoProvider).rememberNames(id, title: _title.text, artist: _artist.text);
      }
      // Android tarda un momento en registrar el archivo nuevo.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await ref.read(libraryProvider.notifier).load();
      if (mounted) setState(() => _step = _Step.done);
    } on DownloadCancelled {
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _fail('No se pudo descargar esta canción.', e);
    }
  }

  void _playNow() {
    final lib = ref.read(libraryProvider).tracks;
    final title = _title.text.trim().toLowerCase();
    final i = lib.indexWhere((t) => t.title.toLowerCase() == title);
    if (i >= 0) ref.read(playerProvider).playList(lib, i);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.download_rounded, color: c.accent),
            const SizedBox(width: 10),
            Text('Descargar canción', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.text)),
          ]),
          const SizedBox(height: 16),
          ..._body(c),
        ]),
      ),
    );
  }

  List<Widget> _body(OndaColors c) {
    switch (_step) {
      case _Step.input:
      case _Step.error:
        return [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Canciones'), icon: Icon(Icons.music_note_outlined)),
              ButtonSegment(value: true, label: Text('Artistas'), icon: Icon(Icons.person_outline)),
            ],
            selected: {_byArtist},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _byArtist = v.first),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: c.accent,
              selectedForegroundColor: c.onAccent,
              foregroundColor: c.text,
              side: BorderSide(color: c.line),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: _byArtist ? 'Nombre del artista' : 'Nombre de la canción o enlace',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(tooltip: 'Pegar', icon: const Icon(Icons.content_paste), onPressed: _paste),
            ),
            onSubmitted: (_) => _lookup(),
          ),
          if (_step == _Step.error) ...[
            const SizedBox(height: 10),
            Text(_error, style: const TextStyle(color: Color(0xFFFF8A5B), height: 1.4)),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: _lookup, icon: const Icon(Icons.search), label: const Text('Buscar'), style: FilledButton.styleFrom(minimumSize: const Size(0, 48))),
        ];
      case _Step.loading:
        return [
          const SizedBox(height: 20),
          Center(child: CircularProgressIndicator(color: c.accent)),
          const SizedBox(height: 12),
          Center(child: Text('Buscando…', style: TextStyle(color: c.muted))),
          const SizedBox(height: 20),
        ];
      case _Step.artists:
        return [
          Row(children: [
            Expanded(child: Text('Artistas', style: TextStyle(color: c.muted))),
            TextButton(onPressed: () => setState(() => _step = _Step.input), child: const Text('Otra búsqueda')),
          ]),
          for (final a in _artists)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 2),
              onTap: () => _openArtist(a),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: c.surface,
                foregroundImage: a.imageUrl.isEmpty ? null : NetworkImage(a.imageUrl),
                child: Icon(Icons.person, color: c.muted),
              ),
              title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
              subtitle: a.name.toLowerCase().endsWith('- topic')
                  ? Text('Canal oficial de música', style: TextStyle(color: c.muted, fontSize: 12))
                  : null,
              trailing: Icon(Icons.chevron_right, color: c.muted),
            ),
        ];
      case _Step.results:
        return [
          Row(children: [
            Expanded(
              child: Text(_resultsTitle,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted)),
            ),
            TextButton(
              onPressed: () => setState(() => _step = _byArtist && _artists.isNotEmpty ? _Step.artists : _Step.input),
              child: Text(_byArtist && _artists.isNotEmpty ? 'Artistas' : 'Otra búsqueda'),
            ),
          ]),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _results.length,
              itemBuilder: (_, i) {
                final m = _results[i];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  onTap: () => _pick(m),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(m.thumbnailUrl, width: 72, height: 48, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(width: 72, height: 48, color: c.surface, child: Icon(Icons.music_note, color: c.muted))),
                  ),
                  title: Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(m.duration == null ? m.channel : '${m.channel} · ${formatDuration(m.duration!)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
                  trailing: Icon(Icons.download_rounded, color: c.accent),
                );
              },
            ),
          ),
        ];
      case _Step.ready:
        final m = _meta!;
        return [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(m.thumbnailUrl, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: c.surface, child: Icon(Icons.music_note, color: c.muted))),
            ),
          ),
          const SizedBox(height: 14),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Nombre de la canción')),
          const SizedBox(height: 10),
          TextField(controller: _artist, decoration: const InputDecoration(labelText: 'Artista')),
          if (m.duration != null) ...[
            const SizedBox(height: 8),
            Text('Duración: ${formatDuration(m.duration!)} · Solo el audio', style: TextStyle(color: c.muted, fontSize: 13)),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download_rounded),
            label: const Text('Descargar'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
          if (_results.isNotEmpty)
            TextButton(onPressed: () => setState(() => _step = _Step.results), child: const Text('Volver a los resultados')),
        ];
      case _Step.downloading:
      case _Step.saving:
        return [
          Text(_title.text, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          const SizedBox(height: 14),
          LinearProgressIndicator(
            value: _step == _Step.saving || _progress == 0 ? null : _progress,
            minHeight: 6,
            color: c.accent,
            backgroundColor: c.line,
          ),
          const SizedBox(height: 8),
          Text(_step == _Step.saving ? 'Guardando en Música…' : 'Descargando ${(_progress * 100).round()} %',
              style: TextStyle(color: c.muted)),
          const SizedBox(height: 10),
          if (_step == _Step.downloading)
            TextButton(onPressed: () => _cancel = true, child: const Text('Cancelar')),
        ];
      case _Step.done:
        return [
          Icon(Icons.check_circle, color: c.accent, size: 48),
          const SizedBox(height: 10),
          Text('Lista: ${_title.text}', textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          Text('Quedó en tu biblioteca (carpeta Música/Musica).', textAlign: TextAlign.center, style: TextStyle(color: c.muted)),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _playNow,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Escuchar ahora'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
          TextButton(
            onPressed: () => setState(() {
              _step = _Step.input;
              _url.clear();
              _meta = null;
              _results = const [];
              _artists = const [];
            }),
            child: const Text('Descargar otra'),
          ),
        ];
    }
  }
}
