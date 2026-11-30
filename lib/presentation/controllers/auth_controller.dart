import 'package:flutter/foundation.dart';

import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/repositories.dart';

enum AuthStatus { unknown, signedOut, signedIn }

/// Estado de la sesión del alumno (login, registro y cierre de sesión).
class AuthController extends ChangeNotifier {
  AuthController(this._auth, this._log);
  final AuthRepository _auth;
  final ActivityLog _log;

  AuthStatus status = AuthStatus.unknown;
  UserProfile? user;

  Future<void> restore() async {
    try {
      user = await _auth.restoreSession();
    } catch (_) {
      user = null;
    }
    status = user == null ? AuthStatus.signedOut : AuthStatus.signedIn;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    user = await _auth.login(email, password);
    status = AuthStatus.signedIn;
    await _log.add('sesión', 'Iniciaste sesión como ${user!.email}.');
    notifyListeners();
  }

  Future<void> register(RegisterRequest request) async {
    user = await _auth.register(request);
    status = AuthStatus.signedIn;
    await _log.add('sesión', 'Creaste tu cuenta ${user!.email}.');
    notifyListeners();
  }

  Future<void> logout() async {
    await _log.add('sesión', 'Cerraste sesión.');
    await _auth.logout();
    user = null;
    status = AuthStatus.signedOut;
    notifyListeners();
  }

  /// El servidor rechazó el token: se regresa al login.
  void sessionExpired() {
    if (status != AuthStatus.signedIn) return;
    user = null;
    status = AuthStatus.signedOut;
    notifyListeners();
  }

  Future<void> setPhoto(String photoFile) async {
    if (user == null) return;
    user = await _auth.setPhoto(user!, photoFile);
    notifyListeners();
  }
}
