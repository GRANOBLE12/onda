import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/palette.dart';
import '../../features/updates/update_service.dart';

/// Muestra "Hay una actualización" y, si la persona acepta, la descarga e instala.
Future<void> showUpdateDialog(BuildContext context, UpdateService service, UpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    // Si es obligatoria, ni el botón atrás ni tocar afuera la cierran.
    builder: (_) => PopScope(canPop: !info.mandatory, child: _UpdateDialog(service: service, info: info)),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.service, required this.info});
  final UpdateService service;
  final UpdateInfo info;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress;
  String? _message;
  File? _file;

  Future<void> _start() async {
    setState(() {
      _progress = 0;
      _message = null;
    });
    try {
      _file ??= await widget.service.download(widget.info, (p) {
        if (mounted) setState(() => _progress = p);
      });
      await _install();
    } catch (_) {
      if (mounted) {
        setState(() {
          _progress = null;
          _message = 'No se pudo descargar. Revisa tu conexión e inténtalo de nuevo.';
        });
      }
    }
  }

  Future<void> _install() async {
    final r = await widget.service.install(_file!);
    if (!mounted) return;
    switch (r) {
      case InstallResult.started:
        if (widget.info.mandatory) {
          // Se queda abierto: si la persona cancela el instalador, puede volver a intentarlo.
          setState(() {
            _progress = null;
            _message = 'Confirma la instalación en la ventana de Android para seguir usando la app.';
          });
        } else {
          Navigator.pop(context);
        }
      case InstallResult.needsPermission:
        setState(() {
          _progress = null;
          _message = 'Android abrió un ajuste: activa "Permitir de esta fuente" para Música, vuelve y toca Instalar.';
        });
      case InstallResult.failed:
        setState(() {
          _progress = null;
          _message = 'No se pudo abrir el instalador. Inténtalo de nuevo.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final info = widget.info;
    final busy = _progress != null;
    return AlertDialog(
      icon: Icon(Icons.system_update, color: c.accent, size: 32),
      title: Text(info.mandatory ? 'Actualización obligatoria: v${info.version}' : 'Hay una actualización: v${info.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (info.notes.isNotEmpty) ...[
            Text(info.notes, style: TextStyle(color: c.text, height: 1.4)),
            const SizedBox(height: 12),
          ],
          if (info.mandatory) ...[
            Text('Para seguir usando la app necesitas instalar esta versión.',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w600, height: 1.4)),
            const SizedBox(height: 8),
          ],
          Text('Descarga de ${info.sizeLabel}. Tus listas y favoritas se conservan.',
              style: TextStyle(color: c.muted, fontSize: 13)),
          if (busy) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress == 0 ? null : _progress, color: c.accent, backgroundColor: c.line),
            const SizedBox(height: 6),
            Text('Descargando ${((_progress ?? 0) * 100).round()} %', style: TextStyle(color: c.muted, fontSize: 12)),
          ],
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: TextStyle(color: c.accent, fontSize: 13, height: 1.4)),
          ],
          const SizedBox(height: 18),
          Center(
            child: Text('Propiedad de Andrés Granoble',
                style: TextStyle(fontSize: 11, letterSpacing: 0.3, color: c.muted.withValues(alpha: 0.45))),
          ),
        ],
      ),
      actions: [
        if (!busy && !info.mandatory) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Más tarde')),
        if (!busy)
          FilledButton(
            onPressed: _file != null ? _install : _start,
            child: Text(_file != null ? 'Instalar' : 'Actualizar'),
          ),
      ],
    );
  }
}
