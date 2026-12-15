import 'dart:typed_data';

import 'track.dart';

/// Patrón Repository: la app pide canciones sin saber de dónde vienen.
/// Hoy salen del MediaStore de Android; mañana podría ser otra fuente.
abstract class TrackRepository {
  /// Última lista conocida (instantánea, desde la base local).
  Future<List<Track>> cached();

  /// Vuelve a leer la música del teléfono y actualiza la copia local.
  Future<List<Track>> scan();

  /// Guarda el nombre, artista o álbum corregidos por la persona.
  /// Se aplican encima de lo que diga Android, en cada escaneo.
  Future<Track> saveEdit(Track track, {required String title, required String artist, required String album});

  /// Nombre y artista para una canción recién descargada (por su id en Android).
  Future<void> rememberNames(int trackId, {required String title, required String artist});

  /// Carátula reducida de una canción, o null si no tiene.
  Future<Uint8List?> artwork(int trackId, {int size = 160});
}
