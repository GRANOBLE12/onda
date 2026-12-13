import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LogEntry {
  const LogEntry(this.time, this.text);
  final DateTime time;
  final String text;
}

/// Registro de pausas y eventos de audio, para saber por qué se detuvo la música
/// (carro, llamada, GPS, desconexión, temporizador…). Guarda las últimas 80 líneas.
class DiagnosticsLog extends ChangeNotifier {
  DiagnosticsLog._();
  static final instance = DiagnosticsLog._();

  static const _key = 'diag_log';
  static const _max = 80;
  SharedPreferences? _prefs;
  final List<LogEntry> _entries = [];

  List<LogEntry> get entries => List.unmodifiable(_entries.reversed);

  void attach(SharedPreferences prefs) {
    _prefs = prefs;
    for (final s in prefs.getStringList(_key) ?? const <String>[]) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        _entries.add(LogEntry(DateTime.fromMillisecondsSinceEpoch(m['t'] as int), m['x'] as String));
      } catch (_) {}
    }
  }

  void add(String text) {
    _entries.add(LogEntry(DateTime.now(), text));
    if (_entries.length > _max) _entries.removeRange(0, _entries.length - _max);
    _prefs?.setStringList(
      _key,
      [for (final e in _entries) jsonEncode({'t': e.time.millisecondsSinceEpoch, 'x': e.text})],
    );
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    _prefs?.remove(_key);
    notifyListeners();
  }

  String asText() => [
        for (final e in entries)
          '${e.time.day.toString().padLeft(2, '0')}/${e.time.month.toString().padLeft(2, '0')} '
              '${e.time.hour.toString().padLeft(2, '0')}:${e.time.minute.toString().padLeft(2, '0')}:'
              '${e.time.second.toString().padLeft(2, '0')}  ${e.text}',
      ].join('\n');
}

final diag = DiagnosticsLog.instance;
