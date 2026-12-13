/// Cómo se repite la cola.
enum RepeatKind { off, all, one }

/// Patrón Strategy: cada modo de repetición sabe su nombre,
/// cuál sigue al tocar el botón y cómo se anuncia a TalkBack.
abstract class RepeatStrategy {
  const RepeatStrategy();

  RepeatKind get kind;
  String get label;
  RepeatStrategy get next;

  static RepeatStrategy of(RepeatKind kind) => switch (kind) {
        RepeatKind.off => const RepeatOff(),
        RepeatKind.all => const RepeatAll(),
        RepeatKind.one => const RepeatOne(),
      };
}

class RepeatOff extends RepeatStrategy {
  const RepeatOff();
  @override
  RepeatKind get kind => RepeatKind.off;
  @override
  String get label => 'Repetir: desactivado';
  @override
  RepeatStrategy get next => const RepeatAll();
}

class RepeatAll extends RepeatStrategy {
  const RepeatAll();
  @override
  RepeatKind get kind => RepeatKind.all;
  @override
  String get label => 'Repetir: toda la cola';
  @override
  RepeatStrategy get next => const RepeatOne();
}

class RepeatOne extends RepeatStrategy {
  const RepeatOne();
  @override
  RepeatKind get kind => RepeatKind.one;
  @override
  String get label => 'Repetir: esta canción';
  @override
  RepeatStrategy get next => const RepeatOff();
}

/// Patrón State: fases del reproductor y transiciones válidas.
enum PlayerPhase {
  stopped,
  loading,
  playing,
  paused;

  bool canGoTo(PlayerPhase to) => switch (this) {
        PlayerPhase.stopped => to == PlayerPhase.loading,
        PlayerPhase.loading => to != PlayerPhase.loading,
        PlayerPhase.playing => to != PlayerPhase.playing,
        PlayerPhase.paused => to != PlayerPhase.paused,
      };
}
