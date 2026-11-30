import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/errors.dart';
import 'token_store.dart';

/// Cliente HTTP de la API REST de ParkMayab.
///
/// - Agrega el token JWT en cada petición.
/// - Convierte la respuesta JSON y los errores del servidor
///   (`{ "error": { "code", "message" } }`) en [AppException].
/// - Traduce fallas de red en [NetworkException].
class ApiClient {
  ApiClient({required this.baseUrl, required this.tokens, http.Client? client})
      : _http = client ?? http.Client();

  final String baseUrl;
  final TokenStore tokens;
  final http.Client _http;

  /// Se llama cuando el servidor rechaza el token (sesión vencida).
  void Function()? onUnauthorized;

  static const _timeout = Duration(seconds: 12);

  /// Encabezado de sesión, p. ej. para descargar imágenes protegidas.
  Map<String, String> get authHeaders =>
      tokens.token == null ? const {} : {'Authorization': 'Bearer ${tokens.token}'};

  /// Convierte una ruta relativa del servidor (p. ej. /static/x.jpg) en URL completa.
  String? resolve(String? path) {
    if (path == null || path.isEmpty) return null;
    return path.startsWith('http') ? path : '$baseUrl$path';
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? {});
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path,
      {Object? body, Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl/api$path')
        .replace(queryParameters: (query == null || query.isEmpty) ? null : query);
    final request = http.Request(method, uri)..headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final token = tokens.token;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(request).timeout(_timeout));
    } on TimeoutException {
      throw const NetworkException('El servidor tardó demasiado en responder.');
    } on SocketException {
      throw const NetworkException();
    } on http.ClientException {
      throw const NetworkException();
    }

    final data = _decode(utf8.decode(res.bodyBytes, allowMalformed: true));
    if (res.statusCode >= 200 && res.statusCode < 300) return data;

    if (res.statusCode == 401 && token != null) {
      onUnauthorized?.call();
      throw const SessionExpiredException();
    }
    final error = data is Map<String, dynamic> ? data['error'] : null;
    throw AppException(
      (error is Map ? error['message'] as String? : null) ??
          'Error del servidor (${res.statusCode}).',
      code: error is Map ? error['code'] as String? : null,
      status: res.statusCode,
    );
  }

  dynamic _decode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}
