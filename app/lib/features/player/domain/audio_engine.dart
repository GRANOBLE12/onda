import '../../library/domain/track.dart';
import 'playback_mode.dart';

enum EngineProcessing { idle, loading, buffering, ready, completed }

/// Foto del estado del motor de audio en un instante.
class EngineSnapshot {
  const EngineSnapshot({
    required this.playing,
    required this.processing,
    required this.position,
    required this.buffered,
    required this.index,
  });

  final bool playing;
  final EngineProcessing processing;
  final Duration position;
  final Duration buffered;
  final int? index;
}

class EqBandInfo {
  const EqBandInfo({required this.centerHz, required this.gain});
  final double centerHz;
  final double gain;
}

class EqInfo {
  const EqInfo({required this.minDb, required this.maxDb, required this.bands});
  final double minDb;
  final double maxDb;
  final List<EqBandInfo> bands;
}

/// Patrón Adapter: la app habla con esta interfaz, nunca con la librería
/// de audio directamente. Si se cambia de librería, solo cambia el adaptador.
abstract class AudioEngine {
  Stream<EngineSnapshot> get snapshots;
  Stream<int?> get currentIndexStream;
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;

  Duration get position;
  Duration? get duration;
  int? get currentIndex;
  bool get playing;

  Future<void> load(List<Track> tracks, {int index = 0, Duration position = Duration.zero});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position, {int? index});
  Future<void> next();
  Future<void> previous();
  Future<void> setShuffle(bool enabled);
  Future<void> setRepeat(RepeatKind kind);

  Future<EqInfo?> equalizerInfo();
  Future<void> setEqualizerEnabled(bool enabled);
  Future<void> setBandGain(int band, double gainDb);

  /// Volumen de la reproducción (0 a 1). Se usa para bajar la música mientras habla el GPS.
  Future<void> setVolume(double volume);

  /// Volumen extra por encima del máximo normal, en decibeles (0 = apagado).
  Future<void> setLoudness(double gainDb);

  Future<void> dispose();
}
