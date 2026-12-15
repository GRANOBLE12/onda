import 'package:flutter_test/flutter_test.dart';
import 'package:onda/features/downloads/youtube_downloader.dart';
import 'package:onda/features/library/domain/track.dart';
import 'package:onda/features/lyrics/lyrics_repository.dart';
import 'package:onda/features/player/application/player_controller.dart';
import 'package:onda/features/player/domain/playback_mode.dart';
import 'package:onda/features/updates/update_service.dart';

void main() {
  group('Repetir (Strategy)', () {
    test('cicla desactivado → todo → una → desactivado', () {
      RepeatStrategy s = const RepeatOff();
      expect(s.kind, RepeatKind.off);
      s = s.next;
      expect(s.kind, RepeatKind.all);
      s = s.next;
      expect(s.kind, RepeatKind.one);
      s = s.next;
      expect(s.kind, RepeatKind.off);
    });

    test('of() devuelve la estrategia correcta', () {
      for (final k in RepeatKind.values) {
        expect(RepeatStrategy.of(k).kind, k);
      }
    });
  });

  group('Fases del reproductor (State)', () {
    test('desde detenido solo se puede pasar a cargando', () {
      expect(PlayerPhase.stopped.canGoTo(PlayerPhase.loading), isTrue);
      expect(PlayerPhase.stopped.canGoTo(PlayerPhase.playing), isFalse);
    });
    test('reproduciendo ⇄ pausado', () {
      expect(PlayerPhase.playing.canGoTo(PlayerPhase.paused), isTrue);
      expect(PlayerPhase.paused.canGoTo(PlayerPhase.playing), isTrue);
    });
  });

  group('Perfiles del ecualizador', () {
    test('se adaptan a teléfonos con otro número de bandas', () {
      final p = EqPreset.all.firstWhere((e) => e.id == 'carro');
      expect(p.valueFor(0, 5), 6);
      expect(p.valueFor(4, 5), 4);
      expect(p.valueFor(0, 10), 6);
      expect(p.valueFor(9, 10), 4);
      final mid = p.valueFor(5, 10);
      expect(mid, inInclusiveRange(-10, 10));
    });
  });

  group('Canción (Track)', () {
    test('limpia valores desconocidos del MediaStore', () {
      final t = Track.fromMap({'id': 1, 'title': '  ', 'artist': '<unknown>', 'album': null, 'uri': 'content://x/1'});
      expect(t.title, 'Sin título');
      expect(t.artist, 'Artista desconocido');
      expect(t.album, 'Álbum desconocido');
      expect(Track.fromMap(t.toMap()), t);
    });
  });

  group('Actualizaciones', () {
    test('detecta la marca de obligatoria', () {
      expect(UpdateInfo.marker.hasMatch('Arreglo grave [obligatoria]'), isTrue);
      expect(UpdateInfo.marker.hasMatch('[ OBLIGATORIO ] cambio'), isTrue);
      expect(UpdateInfo.marker.hasMatch('Mejoras normales'), isFalse);
    });
  });

  group('Letras LRC', () {
    test('lee tiempos y ubica la línea actual', () {
      final lines = Lyrics.parseLrc('[ar:x]\n[00:01.50] Primera\n[00:04.00]Segunda\n[01:02.3] Tercera');
      expect(lines.length, 3);
      expect(lines[0].time, const Duration(seconds: 1, milliseconds: 500));
      expect(lines[2].time, const Duration(minutes: 1, seconds: 2, milliseconds: 300));
      final l = Lyrics(lines: lines, source: 'manual');
      expect(l.indexAt(Duration.zero), -1);
      expect(l.indexAt(const Duration(seconds: 2)), 0);
      expect(l.indexAt(const Duration(seconds: 10)), 1);
      expect(l.indexAt(const Duration(minutes: 5)), 2);
    });
  });

  group('Descargas: nombre y artista', () {
    test('separa artista y canción y limpia el título', () {
      expect(YoutubeDownloader.splitArtistTitle('Karol G - Provenza (Official Video)', 'KarolGVEVO'), ('Karol G', 'Provenza'));
      expect(YoutubeDownloader.splitArtistTitle('Abusadora [Video Oficial]', 'Oro Solido - Topic'), ('Oro Solido', 'Abusadora'));
      expect(YoutubeDownloader.extractUrl('Mira esto https://youtu.be/abc123XYZ_0 jaja'), 'https://youtu.be/abc123XYZ_0');
    });
  });
}
