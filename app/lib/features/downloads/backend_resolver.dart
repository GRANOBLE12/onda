import 'dart:convert';
import 'dart:io';

/// Resultado de pedirle al backend de Render que resuelva un video.
class BackendResolveResult {
  const BackendResolveResult({required this.ok, this.url, this.mime, this.error});

  final bool ok;
  final String? url;
  final String? mime;
  final String? error;
}

/// Último recurso cuando youtube_explode_dart (androidSdkless/androidVr) no
/// puede reproducir un video (bloqueo de bot-check de YouTube). Le pide a
/// nuestro propio servidor (yt-dlp corriendo en Render, ver /server) la URL
/// directa del audio; yt-dlp tiene muchos más clientes y fallbacks de los
/// que youtube_explode_dart podrá tener nunca.
///
/// IMPORTANTE: después de desplegar el Blueprint de Render, confirmar que
/// [_baseUrl] coincide con la URL real que Render asignó al servicio
/// "onda-resolver" (puede variar si ese nombre ya estaba tomado).
class BackendResolver {
  static const _baseUrl = 'https://onda-resolver.onrender.com';

  /// Si se configuró ONDA_SHARED_KEY en Render, poner el mismo valor acá.
  static const _sharedKey = '';

  static Future<BackendResolveResult> resolve(String videoId) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      // El free tier de Render "duerme" tras inactividad: la primera
      // petición puede tardar 30-60s en despertar el servicio.
      final req = await client
          .getUrl(Uri.parse('$_baseUrl/resolve/$videoId'))
          .timeout(const Duration(seconds: 60));
      if (_sharedKey.isNotEmpty) req.headers.set('X-Onda-Key', _sharedKey);
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await res.transform(utf8.decoder).join();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (res.statusCode != 200) {
        return BackendResolveResult(ok: false, error: data['error']?.toString() ?? 'Error del servidor (${res.statusCode})');
      }
      return BackendResolveResult(ok: true, url: data['url']?.toString(), mime: data['mime']?.toString());
    } catch (e) {
      return BackendResolveResult(ok: false, error: 'No se pudo contactar al servidor de respaldo: $e');
    } finally {
      client.close(force: true);
    }
  }
}
