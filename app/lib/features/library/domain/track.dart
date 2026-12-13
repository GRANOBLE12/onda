/// Una canción del teléfono, tal como la indexa Android (MediaStore).
class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.duration,
    required this.uri,
    required this.dateAdded,
    this.folder = '',
  });

  final int id;
  final String title;
  final String artist;
  final String album;
  final int albumId;
  final Duration duration;
  final String uri;
  final int dateAdded;

  /// Carpeta donde está el archivo (por ejemplo "Music" o "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Audio").
  final String folder;

  factory Track.fromMap(Map<dynamic, dynamic> m) => Track(
        id: (m['id'] as num).toInt(),
        title: _clean(m['title'], 'Sin título'),
        artist: _clean(m['artist'], 'Artista desconocido'),
        album: _clean(m['album'], 'Álbum desconocido'),
        albumId: (m['albumId'] as num?)?.toInt() ?? 0,
        duration: Duration(milliseconds: (m['duration'] as num?)?.toInt() ?? 0),
        uri: m['uri'] as String,
        dateAdded: (m['dateAdded'] as num?)?.toInt() ?? 0,
        folder: (m['folder'] as String?) ?? '',
      );

  Track copyWith({String? title, String? artist, String? album}) => Track(
        id: id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        albumId: albumId,
        duration: duration,
        uri: uri,
        dateAdded: dateAdded,
        folder: folder,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'albumId': albumId,
        'duration': duration.inMilliseconds,
        'uri': uri,
        'dateAdded': dateAdded,
        'folder': folder,
      };

  static String _clean(Object? v, String fallback) {
    final s = (v as String?)?.trim();
    if (s == null || s.isEmpty || s == '<unknown>') return fallback;
    return s;
  }

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
