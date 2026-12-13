import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.build,
    required this.version,
    required this.url,
    required this.sizeBytes,
    required this.notes,
    this.mandatory = false,
  });

  final int build;
  final String version;
  final String url;
  final int sizeBytes;
  final String notes;

  /// Si es obligatoria, el aviso no deja seguir usando la app hasta actualizar.
  final bool mandatory;

  /// Marca que se pone en las notas de la versión (mensaje del commit) para volverla obligatoria.
  static final marker = RegExp(r'\[\s*obligatori[ao]\s*\]', caseSensitive: false);

  String get sizeLabel => '${(sizeBytes / (1024 * 1024)).toStringAsFixed(0)} MB';
}

enum InstallResult { started, needsPermission, failed }

/// Busca versiones nuevas en los Releases públicos de GitHub
/// y las instala con el instalador oficial de Android.
class UpdateService {
  UpdateService({this.repo = 'GRANOBLE12/onda'});

  final String repo;
  static const _channel = MethodChannel('onda/system');

  Future<({String name, int code})> currentVersion() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('appVersion') ?? const {};
    return (name: (m['name'] as String?) ?? '', code: (m['code'] as num?)?.toInt() ?? 0);
  }

  /// Devuelve la actualización disponible, o null si ya está al día o no hay internet.
  Future<UpdateInfo?> check() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final current = await currentVersion();
      final req = await client.getUrl(Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'Onda-app');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      final json = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String?) ?? '';
      final build = int.tryParse(tag.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (build <= current.code) return null;

      final assets = ((json['assets'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final apk = assets.where((a) => ((a['name'] as String?) ?? '').endsWith('.apk')).firstOrNull;
      if (apk == null) return null;
      final name = apk['name'] as String;
      return UpdateInfo(
        build: build,
        version: RegExp(r'v([0-9][0-9.]*)').firstMatch(name)?.group(1)?.replaceAll(RegExp(r'\.$'), '') ?? tag,
        url: apk['browser_download_url'] as String,
        sizeBytes: (apk['size'] as num?)?.toInt() ?? 0,
        notes: ((json['body'] as String?) ?? '').replaceAll(UpdateInfo.marker, '').trim(),
        mandatory: UpdateInfo.marker.hasMatch((json['body'] as String?) ?? '') ||
            UpdateInfo.marker.hasMatch((json['name'] as String?) ?? ''),
      );
    } catch (_) {
      return null; // Sin internet o GitHub no responde: se intenta la próxima vez.
    } finally {
      client.close(force: true);
    }
  }

  /// Descarga el APK mostrando el progreso (0..1).
  Future<File> download(UpdateInfo info, void Function(double progress) onProgress) async {
    final dir = await _channel.invokeMethod<String>('updatesDir');
    final file = File('$dir/onda-${info.build}.apk');
    if (await file.exists() && info.sizeBytes > 0 && await file.length() == info.sizeBytes) {
      onProgress(1);
      return file;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(info.url));
      req.headers.set(HttpHeaders.userAgentHeader, 'Onda-app');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('Descarga fallida (${res.statusCode})');
      final total = res.contentLength > 0 ? res.contentLength : info.sizeBytes;
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk in res) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      return file;
    } catch (e) {
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<InstallResult> install(File apk) async {
    try {
      final r = await _channel.invokeMethod<String>('installApk', {'path': apk.path});
      return switch (r) {
        'STARTED' => InstallResult.started,
        'NEEDS_PERMISSION' => InstallResult.needsPermission,
        _ => InstallResult.failed,
      };
    } catch (_) {
      return InstallResult.failed;
    }
  }
}
