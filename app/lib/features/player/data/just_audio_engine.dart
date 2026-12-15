import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/diagnostics.dart';
import '../../library/domain/track.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_mode.dart';

/// Adaptador sobre just_audio. Todo lo específico de la librería vive aquí.
class JustAudioEngine implements AudioEngine {
  JustAudioEngine() {
    _player = AudioPlayer(
      // Las interrupciones (llamadas, GPS, carro, desconexiones) las maneja la app,
      // no la librería: así ninguna pausa se salta las protecciones para el carro.
      handleInterruptions: false,
      audioPipeline: AudioPipeline(androidAudioEffects: [_loudness, _eq]),
    );
    _player.playbackEventStream.listen(
      (_) => _emit(),
      onError: (Object e, StackTrace st) => _skipBroken(),
    );
    _player.playingStream.listen((_) => _emit());
  }

  final AndroidEqualizer _eq = AndroidEqualizer();
  final AndroidLoudnessEnhancer _loudness = AndroidLoudnessEnhancer();
  late final AudioPlayer _player;
  final _snapshots = StreamController<EngineSnapshot>.broadcast();

  /// Configura la sesión de audio: pausa en llamadas (lo hace just_audio),
  /// al desconectar audífonos o Bluetooth (becomingNoisy) y avisa cuando
  /// se conecta un casco, audífono o carro.
  static Future<void> configureSession({
    required void Function() onBecomingNoisy,
    required void Function() onHeadsetConnected,
    required void Function(bool begin, AudioInterruptionType type) onInterruption,
  }) async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    session.becomingNoisyEventStream.listen((_) {
      diag.add('Android avisó: se desconectó la salida de audio (Bluetooth/audífono)');
      onBecomingNoisy();
    });
    session.interruptionEventStream.listen((e) {
      final que = switch (e.type) {
        AudioInterruptionType.duck => 'bajar volumen (GPS o aviso)',
        AudioInterruptionType.pause => 'pausa temporal (llamada, carro u otra app)',
        AudioInterruptionType.unknown => 'otra app o el carro tomó el audio',
      };
      diag.add(e.begin ? 'Interrupción: $que' : 'Fin de la interrupción: $que');
      onInterruption(e.begin, e.type);
    });
    session.devicesChangedEventStream.listen((event) {
      String names(Set<AudioDevice> ds) => ds.map((d) => '${d.name} (${d.type.name})').join(', ');
      if (event.devicesAdded.isNotEmpty) diag.add('Se conectó: ${names(event.devicesAdded)}');
      if (event.devicesRemoved.isNotEmpty) diag.add('Se desconectó: ${names(event.devicesRemoved)}');
      final added = event.devicesAdded.any((d) {
        final t = d.type.name.toLowerCase();
        return t.contains('bluetooth') || t.contains('headset') || t.contains('headphones');
      });
      if (added) onHeadsetConnected();
    });
  }

  void _emit() {
    if (_snapshots.isClosed) return;
    if (_player.processingState == ProcessingState.completed && _lastState != ProcessingState.completed) {
      diag.add('Se terminó la cola de reproducción');
    }
    _lastState = _player.processingState;
    _snapshots.add(EngineSnapshot(
      playing: _player.playing,
      processing: _mapState(_player.processingState),
      position: _player.position,
      buffered: _player.bufferedPosition,
      index: _player.currentIndex,
    ));
  }

  /// Si un archivo está dañado, se salta al siguiente en vez de trabarse.
  Future<void> _skipBroken() async {
    diag.add('Error al leer un archivo: se salta a la siguiente');
    try {
      if (_player.hasNext) {
        await _player.seekToNext();
        unawaited(_player.play());
      } else {
        await _player.pause();
      }
    } catch (_) {
      // Último recurso: dejar el reproductor en pausa.
    }
  }

  static EngineProcessing _mapState(ProcessingState s) => switch (s) {
        ProcessingState.idle => EngineProcessing.idle,
        ProcessingState.loading => EngineProcessing.loading,
        ProcessingState.buffering => EngineProcessing.buffering,
        ProcessingState.ready => EngineProcessing.ready,
        ProcessingState.completed => EngineProcessing.completed,
      };

  ProcessingState? _lastState;

  @override
  Stream<EngineSnapshot> get snapshots => _snapshots.stream;
  @override
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<Duration?> get durationStream => _player.durationStream;
  @override
  Duration get position => _player.position;
  @override
  Duration? get duration => _player.duration;
  @override
  int? get currentIndex => _player.currentIndex;
  @override
  bool get playing => _player.playing;

  @override
  Future<void> load(List<Track> tracks, {int index = 0, Duration position = Duration.zero}) async {
    final sources = [for (final t in tracks) AudioSource.uri(Uri.parse(t.uri), tag: t.id)];
    try {
      await _player.setAudioSources(sources, initialIndex: index, initialPosition: position);
    } on PlayerException {
      await _skipBroken();
    }
  }

  @override
  Future<void> play() async {
    // play() de just_audio termina cuando se pausa; no se espera.
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position, {int? index}) => _player.seek(position, index: index);

  @override
  Future<void> next() async {
    if (_player.hasNext) await _player.seekToNext();
  }

  @override
  Future<void> previous() async {
    // Como en cualquier reproductor: si ya avanzó más de 3 s, vuelve al inicio.
    if (_player.position > const Duration(seconds: 3) || !_player.hasPrevious) {
      await _player.seek(Duration.zero);
    } else {
      await _player.seekToPrevious();
    }
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    if (enabled) await _player.shuffle();
    await _player.setShuffleModeEnabled(enabled);
  }

  @override
  Future<void> setRepeat(RepeatKind kind) => _player.setLoopMode(switch (kind) {
        RepeatKind.off => LoopMode.off,
        RepeatKind.all => LoopMode.all,
        RepeatKind.one => LoopMode.one,
      });

  @override
  Future<EqInfo?> equalizerInfo() async {
    try {
      final p = await _eq.parameters;
      return EqInfo(
        minDb: p.minDecibels,
        maxDb: p.maxDecibels,
        bands: [for (final b in p.bands) EqBandInfo(centerHz: b.centerFrequency, gain: b.gain)],
      );
    } catch (_) {
      // El ecualizador solo existe cuando ya hay audio cargado.
      return null;
    }
  }

  @override
  Future<void> setEqualizerEnabled(bool enabled) => _eq.setEnabled(enabled);

  @override
  Future<void> setBandGain(int band, double gainDb) async {
    final p = await _eq.parameters;
    if (band < 0 || band >= p.bands.length) return;
    await p.bands[band].setGain(gainDb.clamp(p.minDecibels, p.maxDecibels).toDouble());
  }

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume.clamp(0.0, 1.0).toDouble());

  @override
  Future<void> setLoudness(double gainDb) async {
    try {
      await _loudness.setTargetGain(gainDb);
      await _loudness.setEnabled(gainDb > 0);
    } catch (_) {
      // Algunos teléfonos no tienen este efecto: la app sigue normal.
    }
  }

  @override
  Future<void> dispose() async {
    await _snapshots.close();
    await _player.dispose();
  }
}
