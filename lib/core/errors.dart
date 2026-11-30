/// Excepción de la aplicación con un mensaje apto para mostrarse al usuario.
/// Las capas inferiores (data/services) traducen errores técnicos a esta clase.
class AppException implements Exception {
  final String message;

  /// Código de error del servidor (p. ej. SLOT_TAKEN), si lo hay.
  final String? code;

  /// Código HTTP de la respuesta, si vino del servidor.
  final int? status;

  const AppException(this.message, {this.code, this.status});

  @override
  String toString() => message;
}

/// No hubo comunicación con el servidor (sin internet, tiempo agotado…).
class NetworkException extends AppException {
  const NetworkException([
    super.message = 'Sin conexión con el servidor. Revisa tu internet.',
  ]);
}

/// La sesión ya no es válida (token vencido o cuenta borrada).
class SessionExpiredException extends AppException {
  const SessionExpiredException()
      : super('Tu sesión expiró. Vuelve a iniciar sesión.', status: 401);
}
