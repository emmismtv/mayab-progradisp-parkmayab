/// Constantes globales de la aplicación.
class AppConstants {
  AppConstants._();

  /// URL del servidor (API REST desplegada en EasyPanel).
  /// Se puede cambiar al compilar: --dart-define=API_URL=http://192.168.1.10:3000
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://lightapps-parkmayab-api.e8y8er.easypanel.host',
  );

  /// Centro del campus (Universidad Anáhuac Mayab, Carretera Mérida-Progreso).
  /// Se puede calibrar desde Ajustes.
  static const double defaultCampusLat = 21.111;
  static const double defaultCampusLng = -89.6128;

  /// Radio en el que se permite apartar lugar (2 km).
  static const double defaultRadiusMeters = 2000;

  /// Minutos que dura una reserva antes de expirar.
  static const int reservationMinutes = 15;

  /// Contenido del QR que está impreso en la pluma de entrada.
  static const String gateQrPayload = 'PARKMAYAB|ENTRADA-1';

  /// Cada cuántos segundos se actualiza la disponibilidad en vivo.
  static const int livePollSeconds = 5;

  /// Estructura del edificio de estacionamiento.
  static const int floors = 3;
  static const List<String> wings = ['A', 'B'];
  static const int slotsPerWing = 10;

  /// Nombre del archivo plano de la bitácora (JSON Lines).
  static const String activityLogFile = 'bitacora.jsonl';
}
