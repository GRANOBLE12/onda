import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/palette.dart';
import '../../core/providers.dart';
import '../../features/library/domain/track.dart';

/// Carátula de una canción. Si no tiene imagen, dibuja una generada
/// con el color del álbum, igual que en el diseño.
class Artwork extends ConsumerStatefulWidget {
  const Artwork({super.key, required this.track, this.size = 48, this.radius = 12, this.circle = false});

  final Track? track;
  final double size;
  final double radius;
  final bool circle;

  @override
  ConsumerState<Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends ConsumerState<Artwork> {
  Future<Uint8List?>? _future;
  int? _loadedFor;

  void _load() {
    final t = widget.track;
    if (t == null || _loadedFor == t.id) return;
    _loadedFor = t.id;
    final px = (widget.size * MediaQuery.devicePixelRatioOf(context)).round().clamp(64, 720);
    // Tamaños redondeados para reutilizar la caché.
    final bucket = px <= 160 ? 160 : (px <= 360 ? 360 : 720);
    _future = ref.read(trackRepoProvider).artwork(t.id, size: bucket);
  }

  @override
  Widget build(BuildContext context) {
    _load();
    final t = widget.track;
    final placeholder = _Generated(seed: t?.albumId ?? 0, size: widget.size);
    final child = t == null
        ? placeholder
        : FutureBuilder<Uint8List?>(
            future: _future,
            builder: (context, snap) {
              final bytes = snap.data;
              if (bytes == null || bytes.isEmpty) return placeholder;
              return Image.memory(
                bytes,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => placeholder,
              );
            },
          );
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: widget.circle
            ? ClipOval(child: child)
            : ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: child),
      ),
    );
  }
}

class _Generated extends StatelessWidget {
  const _Generated({required this.seed, required this.size});
  final int seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = OndaColors.artColors;
    final base = colors[seed.abs() % colors.length];
    final dark = Color.lerp(base, Colors.black, 0.62)!;
    return Container(
      width: size,
      height: size,
      color: base,
      alignment: Alignment.center,
      child: Container(
        width: size * 0.62,
        height: size * 0.62,
        decoration: BoxDecoration(shape: BoxShape.circle, color: dark),
        alignment: Alignment.center,
        child: Container(
          width: size * 0.16,
          height: size * 0.16,
          decoration: BoxDecoration(shape: BoxShape.circle, color: context.onda.accent),
        ),
      ),
    );
  }
}
