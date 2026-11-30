import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Guarda el token de sesión y los datos básicos del alumno en
/// SharedPreferences, para no pedir el login cada vez que se abre la app.
class TokenStore {
  static const _kToken = 'auth_token';
  static const _kUser = 'auth_user';

  String? _token;
  String? get token => _token;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(_kToken);
    } catch (_) {
      _token = null;
    }
  }

  Future<void> save(String token, Map<String, dynamic> user) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken, token);
    await prefs.setString(_kUser, jsonEncode(user));
  }

  Future<void> saveUser(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUser, jsonEncode(user));
  }

  Future<Map<String, dynamic>?> cachedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kUser);
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
  }
}
