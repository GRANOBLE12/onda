import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart' show AudioInterruptionType;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/diagnostics.dart';

import '../../library/domain/track.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_mode.dart';
import 'onda_audio_handler.dart';

enum SleepOption {
  min15('15 min', Duration(minutes: 15)),
  min30('30 min', Duration(minutes: 30)),
  min60('1 hora', Duration(hours: 1)),
  endOfTrack('Al final', null);

  const SleepOption(this.label, this.duration);
  final String label;
  final Duration? duration;
}

/// Temporizador para dormir.
class SleepTimer extends ChangeNotifier {
  SleepTimer(this._handler, this._engine);

  final OndaAudioHandler _handler;
  final AudioEngine _engine;
  SleepOption? active;
  DateTime? endsAt;
  Timer? _timer;
  StreamSubscription<int?>? _indexSub;

  void start(SleepOption option) {
    cancel(notify: false);
    active = option;
    if (option.duration != null) {
      endsAt = DateTime.now().add(option.duration!);
      _timer = Timer(option.duration!, _fire);
    } else {
      final startIndex = _engine.currentIndex;
      _indexSub = _engine.currentIndexStream.where((i) => i != startIndex).listen((_) => _fire());
    }
    notifyListeners();
  }

  void _fire() {
    _handler.nextPauseReason = 'temporizador para dormir';
    unawaited(_handler.pause());
    cancel();
  }

  void cancel({bool notify = true}) {
    _timer?.cancel();
    _timer = null;
    _indexSub?.cancel();
    _indexSub = null;
    active = null;
    endsAt = null;
    if (notify) notifyListeners();
  }
}

/// Perfiles del ecualizador en escala -10..10; se ajustan al rango real del teléfono.
class EqPreset {
  const EqPreset(this.id, this.name, this.values);
  final String id;
  final String name;
  final List<double> values;

  static const all = <EqPreset>[
    EqPreset('plano', 'Plano', [0, 0, 0, 0, 0]),
    EqPreset('bajos', 'Más bajos', [8, 5, 0, -1, 0]),
    EqPreset('voz', 'Voz', [-2, 0, 5, 4, 1]),
    EqPreset('rock', 'Rock', [5, 3, -1, 3, 5]),
    EqPreset('carro', 'Carro', [6, 3, 0, 2, 4]),
    EqPreset('acustico', 'Acústico', [3, 1, 2, 3, 2]),
  ];

  /// Valor del perfil para la banda [i] de [count] (los teléfonos pueden tener 5 bandas o más).
  double valueFor(int i, int count) {
    if (count <= 1) return values.first;
    final pos = i * (values.length - 1) / (count - 1);
    final lo = pos.floor();
    final hi = pos.ceil().clamp(0, values.length - 1);
    final f = pos - lo;
    return values[lo] * (1 - f) + values[hi] * f;
  }
}

class EqualizerController extends ChangeNotifier {
  EqualizerController(this._engine, this._prefs) {
    enabled = _prefs.getBool('eq_on') ?? false;
    presetId = _prefs.getString('eq_preset') ?? 'plano';
    custom = (_prefs.getStringList('eq_custom') ?? const <String>[]).map((v) => double.tryParse(v) ?? 0).toList();
    bassBoost = _prefs.getBool('bass_boost') ?? false;
    loudnessDb = _prefs.getDouble('loudness_db') ?? 0;
  }

  /// Refuerzo de bajos: se suma encima del perfil elegido.
  late bool bassBoost;

  /// Volumen extra en decibeles (0 a 10).
  late double loudnessDb;
  static const maxLoudnessDb = 10.0;

  Future<void> setBassBoost(bool v) async {
    bassBoost = v;
    await _prefs.setBool('bass_boost', v);
    await _apply();
    notifyListeners();
  }

  Future<void> setLoudness(double db) async {
    loudnessDb = db.clamp(0, maxLoudnessDb).toDouble();
    notifyListeners();
    await _prefs.setDouble('loudness_db', loudnessDb);
    await _engine.setLoudness(loudnessDb);
  }

  /// Cuánto suben los bajos en cada banda (más en las graves, nada en las agudas).
  double _bassOffset(int i, EqInfo inf) {
    if (!bassBoost) return 0;
    final hz = inf.bands[i].centerHz;
    final boost = inf.maxDb * 0.45;
    if (hz < 150) return boost;
    if (hz < 400) return boost * 0.6;
    if (hz < 1000) return boost * 0.15;
    return 0;
  }

  static const customId = 'personalizado';

  /// Ganancias propias del usuario, en decibeles, una por banda.
  List<double> custom = [];

  bool get isCustom => presetId == customId;

  final AudioEngine _engine;
  final SharedPreferences _prefs;
  late bool enabled;
  late String presetId;
  EqInfo? info;

  EqPreset get preset => EqPreset.all.firstWhere((p) => p.id == presetId, orElse: () => EqPreset.all.first);

  /// Bandas típicas de Android, para mostrar el ecualizador desde el inicio.
  /// Cuando suena la primera canción se reemplazan por las reales del teléfono.
  static const _fallback = EqInfo(minDb: -15, maxDb: 15, bands: [
    EqBandInfo(centerHz: 60, gain: 0),
    EqBandInfo(centerHz: 230, gain: 0),
    EqBandInfo(centerHz: 910, gain: 0),
    EqBandInfo(centerHz: 3600, gain: 0),
    EqBandInfo(centerHz: 14000, gain: 0),
  ]);

  EqInfo get displayInfo => info ?? _fallback;

  /// true cuando el ecualizador real del teléfono ya está conectado.
  bool get live => info != null;

  /// Se llama cuando ya hay audio cargado (antes no existe el ecualizador).
  Future<void> refresh() async {
    info = await _engine.equalizerInfo();
    if (info != null) await _apply();
    if (loudnessDb > 0) await _engine.setLoudness(loudnessDb);
    notifyListeners();
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    await _prefs.setBool('eq_on', v);
    await _apply();
    notifyListeners();
  }

  Future<void> choose(EqPreset p) async {
    presetId = p.id;
    enabled = true;
    await _prefs.setString('eq_preset', p.id);
    await _prefs.setBool('eq_on', true);
    await _apply();
    notifyListeners();
  }

  double _presetValue(int i, EqInfo inf) => preset.valueFor(i, inf.bands.length) / 10 * inf.maxDb;

  /// Lo que dice el perfil (o lo personalizado), sin el refuerzo de bajos.
  double _baseValue(int i, EqInfo inf) {
    if (!enabled) return 0;
    if (isCustom) return i < custom.length ? custom[i] : 0;
    return _presetValue(i, inf);
  }

  /// Lo que realmente suena en la banda: perfil + refuerzo de bajos.
  double bandValue(int i) {
    final inf = displayInfo;
    return (_baseValue(i, inf) + _bassOffset(i, inf)).clamp(inf.minDb, inf.maxDb).toDouble();
  }

  /// El usuario mueve una banda con el dedo: pasa a "Personalizado"
  /// partiendo de lo que estaba sonando, para que no salte de golpe.
  Future<void> setCustomBand(int band, double db) async {
    final inf = displayInfo;
    if (!isCustom || custom.length != inf.bands.length) {
      custom = [for (var i = 0; i < inf.bands.length; i++) _baseValue(i, inf)];
      presetId = customId;
      await _prefs.setString('eq_preset', customId);
    }
    if (!enabled) {
      enabled = true;
      await _prefs.setBool('eq_on', true);
      await _engine.setEqualizerEnabled(true).catchError((Object _) {});
    }
    // Lo que la persona arrastra es el valor final; se descuenta el refuerzo de bajos.
    custom[band] = (db - _bassOffset(band, inf)).clamp(inf.minDb, inf.maxDb).toDouble();
    notifyListeners();
    await _prefs.setStringList('eq_custom', custom.map((v) => v.toStringAsFixed(1)).toList());
    if (info != null) {
      try {
        await _engine.setBandGain(band, bandValue(band));
      } catch (_) {}
    }
  }

  Future<void> chooseCustom() async {
    final inf = displayInfo;
    if (custom.length != inf.bands.length) {
      custom = [for (var i = 0; i < inf.bands.length; i++) i < custom.length ? custom[i] : 0];
    }
    presetId = customId;
    enabled = true;
    await _prefs.setString('eq_preset', customId);
    await _prefs.setBool('eq_on', true);
    await _apply();
    notifyListeners();
  }

  Future<void> resetCustom() async {
    custom = [for (var i = 0; i < displayInfo.bands.length; i++) 0];
    await _prefs.setStringList('eq_custom', custom.map((v) => v.toStringAsFixed(1)).toList());
    await _apply();
    notifyListeners();
  }

  Future<void> _apply() async {
    try {
      await _engine.setEqualizerEnabled(enabled || bassBoost);
      final inf = info ?? await _engine.equalizerInfo();
      if (inf == null) return; // Se aplicará al sonar la primera canción.
      info = inf;
      for (var i = 0; i < inf.bands.length; i++) {
        await _engine.setBandGain(i, bandValue(i));
      }
    } catch (_) {
      // Algunos teléfonos no exponen ecualizador: la app sigue funcionando.
    }
  }
}

/// Si la música se pausó porque se desconectó el casco, audífono o carro,
/// la retoma al volver a conectarse (dentro de 30 minutos). Nunca arranca sola de la nada.
class AutoResume extends ChangeNotifier {
  AutoResume(this._handler, this._engine, this._prefs) {
    enabled = _prefs.getBool('auto_resume') ?? true;
  }

  final OndaAudioHandler _handler;
  final AudioEngine _engine;
  final SharedPreferences _prefs;
  bool _pausedByInterruption = false;
  bool _ducked = false;

  /// Llamadas, GPS, asistente de voz, el carro u otra app que toma el audio.
  void onInterruption(bool begin, AudioInterruptionType type) {
    final playing = _handler.playbackState.value.playing;
    if (begin) {
      switch (type) {
        case AudioInterruptionType.duck:
          // El GPS habla: solo se baja el volumen, no se pausa.
          _ducked = true;
          unawaited(_engine.setVolume(0.3));
        case AudioInterruptionType.pause:
          // Llamada o asistente: se pausa y se retoma al terminar.
          if (playing) {
            _pausedByInterruption = true;
            _handler.nextPauseReason = 'llamada, asistente o aviso del carro (se retomará)';
            unawaited(_handler.pause());
          }
        case AudioInterruptionType.unknown:
          if (!playing) return;
          if (_handler.inExternalGuard) {
            // Recién conectado al carro: suele ser un pitido o el sistema del carro.
            // Se pausa un instante y se recupera el audio.
            diag.add('El carro tomó el audio al conectarse: se recupera en 1,5 s');
            _handler.nextPauseReason = 'el carro tomó el audio al conectarse';
            unawaited(_handler.pause());
            Future.delayed(const Duration(milliseconds: 1500), () {
              if (!_handler.playbackState.value.playing) unawaited(_handler.play());
            });
          } else {
            // Otra app empezó a sonar (YouTube, otro reproductor): se respeta, como Spotify.
            _handler.nextPauseReason = 'otra app empezó a sonar';
            unawaited(_handler.pause());
          }
      }
    } else {
      switch (type) {
        case AudioInterruptionType.duck:
          if (_ducked) unawaited(_engine.setVolume(1.0));
          _ducked = false;
        case AudioInterruptionType.pause:
          if (_pausedByInterruption) {
            _pausedByInterruption = false;
            Future.delayed(const Duration(milliseconds: 600), () {
              if (!_handler.playbackState.value.playing) {
                diag.add('Terminó la llamada o el aviso: la música sigue');
                unawaited(_handler.play());
              }
            });
          }
        case AudioInterruptionType.unknown:
          break;
      }
    }
  }
  late bool enabled;
  DateTime? _pausedByDisconnect;
  static const window = Duration(minutes: 30);

  Future<void> setEnabled(bool v) async {
    enabled = v;
    await _prefs.setBool('auto_resume', v);
    notifyListeners();
  }

  static const _system = MethodChannel('onda/system');

  /// Android avisó que se desconectó la salida: se pausa (para no sonar por el parlante
  /// del celular), pero se comprueba si fue solo un parpadeo del Bluetooth del carro.
  void onDisconnected() {
    final wasPlaying = _handler.playbackState.value.playing;
    if (wasPlaying) _pausedByDisconnect = DateTime.now();
    _handler.nextPauseReason = 'se desconectó el audio';
    unawaited(_handler.pause());
    if (!wasPlaying || !enabled) return;
    // Se revisa a los 1,5 s, 3 s y 5 s: algunos carros tardan en volver a enrutar el audio.
    for (final ms in const [1500, 3000, 5000]) {
      Future.delayed(Duration(milliseconds: ms), () async {
        if (_pausedByDisconnect == null || _handler.playbackState.value.playing) return;
        try {
          final r = await _system.invokeMapMethod<String, dynamic>('externalOutput');
          if (r?['connected'] == true && _pausedByDisconnect != null && !_handler.playbackState.value.playing) {
            diag.add('Era un parpadeo: ${r?['names'] ?? 'el dispositivo'} sigue conectado. Se retoma.');
            _pausedByDisconnect = null;
            unawaited(_handler.play());
          }
        } catch (_) {}
      });
    }
  }

  void onConnected() {
    // Al conectarse el carro o el casco, sus órdenes automáticas de pausa se ignoran 10 s.
    _handler.guardExternalPause(const Duration(seconds: 10));
    final when = _pausedByDisconnect;
    if (!enabled || when == null || DateTime.now().difference(when) > window) return;
    _pausedByDisconnect = null;
    // Pequeña espera para que el Bluetooth termine de conectar el audio.
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!_handler.playbackState.value.playing) {
        diag.add('Se reconectó: la música sigue');
        unawaited(_handler.play());
      }
    });
  }
}

/// Patrón Facade: una sola puerta simple para que las pantallas controlen todo.
class PlayerController {
  PlayerController(this.handler, this._engine, SharedPreferences prefs)
      : sleep = SleepTimer(handler, _engine),
        equalizer = EqualizerController(_engine, prefs),
        autoResume = AutoResume(handler, _engine, prefs) {
    // El widget de inicio se actualiza cuando cambia la canción o play/pausa.
    handler.mediaItem.listen((_) => _syncWidget());
    handler.playbackState.listen((_) => _syncWidget());
    _engine.snapshots.listen((s) {
      if (!_eqReady && s.processing == EngineProcessing.ready) {
        _eqReady = true;
        unawaited(equalizer.refresh());
      }
    });
  }

  final OndaAudioHandler handler;
  final AudioEngine _engine;
  final SleepTimer sleep;
  final EqualizerController equalizer;
  final AutoResume autoResume;
  bool _eqReady = false;

  static const _system = MethodChannel('onda/system');
  String _lastWidget = '';

  void _syncWidget() {
    final t = handler.currentTrack;
    final playing = handler.playbackState.value.playing;
    final key = '${t?.id}|${t?.title}|${t?.artist}|$playing';
    if (t == null || key == _lastWidget) return;
    _lastWidget = key;
    _system.invokeMethod<void>('updateWidget', {
      'trackId': t.id,
      'title': t.title,
      'artist': t.artist,
      'playing': playing,
    }).catchError((Object _) {});
  }

  Stream<MediaItem?> get mediaItem => handler.mediaItem;
  Stream<PlaybackState> get state => handler.playbackState;
  Stream<Duration> get position => _engine.positionStream;
  Stream<Duration?> get duration => _engine.durationStream;
  Stream<List<MediaItem>> get queue => handler.queue;
  PlaybackState get stateNow => handler.playbackState.value;
  Track? get currentTrack => handler.currentTrack;

  Future<void> playList(List<Track> tracks, int index) => handler.playTracks(tracks, index);

  Future<void> shuffleAll(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    final start = math.Random().nextInt(tracks.length);
    await handler.playTracks(tracks, start, autoplay: false);
    await handler.setShuffleMode(AudioServiceShuffleMode.all);
    await handler.play();
  }

  Future<void> toggle() {
    if (!stateNow.playing) return handler.play();
    handler.nextPauseReason = 'botón en la pantalla de la app';
    return handler.pause();
  }
  Future<void> next() => handler.skipToNext();
  Future<void> previous() => handler.skipToPrevious();
  Future<void> seek(Duration d) => handler.seek(d);
  Future<void> jumpTo(int index) => handler.skipToQueueItem(index);

  Future<void> toggleShuffle() => handler.setShuffleMode(
      stateNow.shuffleMode == AudioServiceShuffleMode.none ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none);

  RepeatStrategy get repeat => RepeatStrategy.of(handler.repeatKind);

  Future<void> cycleRepeat() => handler.setRepeatKind(repeat.next.kind);
}
