import 'package:flutter/services.dart';

/// Revisa y pide que Android no cierre la app en segundo plano.
/// En Tecno (HiOS), Xiaomi (MIUI), Samsung y otros, sin esto la música
/// se puede cortar un rato después de apagar la pantalla.
class BatteryService {
  static const _channel = MethodChannel('onda/system');

  Future<bool> isUnrestricted() async {
    try {
      return await _channel.invokeMethod<bool>('batteryUnrestricted') ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> requestUnrestricted() async {
    final ok = await _channel.invokeMethod<bool>('requestBatteryUnrestricted').catchError((Object _) => false);
    if (ok != true) await openAppSettings();
  }

  Future<void> openAppSettings() => _channel.invokeMethod<bool>('openAppSettings').catchError((Object _) => false);

  Future<String> manufacturer() async =>
      (await _channel.invokeMethod<String>('manufacturer').catchError((Object _) => '')) ?? '';

  /// Instrucción extra según la marca (inicio automático / administrador del teléfono).
  static String extraTipFor(String maker) {
    final m = maker.toLowerCase();
    if (m.contains('tecno') || m.contains('infinix') || m.contains('itel')) {
      return 'En Tecno: abre Phone Master › Inicio automático (o Ajustes › Batería › Gestión de inicio de apps) y permite a Música iniciarse sola y ejecutarse en segundo plano.';
    }
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return 'En Xiaomi: Ajustes › Apps › Música › Ahorro de batería › Sin restricciones, y activa Inicio automático.';
    }
    if (m.contains('samsung')) {
      return 'En Samsung: Ajustes › Batería › Límites de uso en segundo plano, y quita a Música de las apps en suspensión.';
    }
    if (m.contains('huawei') || m.contains('honor')) {
      return 'En Huawei: Ajustes › Batería › Inicio de apps › Música › Gestionar manualmente y activa todo.';
    }
    return 'Si la música se corta con la pantalla apagada, revisa que Música no tenga restricciones de batería en los ajustes del teléfono.';
  }
}
