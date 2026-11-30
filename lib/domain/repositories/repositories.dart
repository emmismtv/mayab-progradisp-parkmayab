import '../entities/announcement.dart';
import '../entities/app_settings.dart';
import '../entities/parking_slot.dart';
import '../entities/permit.dart';
import '../entities/reservation.dart';
import '../entities/user_profile.dart';
import '../entities/vehicle.dart';

/// Contratos de datos. La capa de dominio solo conoce estas interfaces
/// (inversión de dependencias): la API REST, SQLite y los archivos viven en
/// la capa data y se inyectan en main.dart.

abstract class AuthRepository {
  /// Recupera la sesión guardada (o null si no hay o ya expiró).
  Future<UserProfile?> restoreSession();
  Future<UserProfile> login(String email, String password);
  Future<UserProfile> register(RegisterRequest request);
  Future<void> logout();

  /// Guarda la foto de perfil (local).
  Future<UserProfile> setPhoto(UserProfile user, String photoFile);
}

abstract class SlotRepository {
  Future<List<ParkingSlot>> byFloor(int floor);
  Future<List<FloorSummary>> summary();
}

abstract class ReservationRepository {
  Future<Reservation?> current();
  Future<List<Reservation>> history({DateTime? from, DateTime? to});
  Future<Reservation> create(ReservationRequest request);
  Future<Reservation> checkIn(int id, String qr);
  Future<Reservation> checkOut(int id);
  Future<Reservation> cancel(int id);

  /// Asocia la foto del vehículo (guardada en el teléfono) a la reserva.
  Future<void> attachPhoto(int id, String photoFile);
}

abstract class VehicleRepository {
  Future<List<Vehicle>> list();
  Future<Vehicle> create(Vehicle vehicle);
  Future<Vehicle> update(Vehicle vehicle);
  Future<void> delete(int id);
}

abstract class PermitRepository {
  /// Mis solicitudes (alumno).
  Future<List<Permit>> mine();
  Future<Permit> submit(PermitRequest request);

  /// Solicitudes para revisión (solo CAA). status: pending, approved o rejected.
  Future<List<Permit>> forReview(PermitStatus status);
  Future<Permit> approve(int id, {String? note});
  Future<Permit> reject(int id, String note);

  /// Encabezados para descargar la foto del comprobante (token de sesión).
  Map<String, String> get evidenceHeaders;
}

abstract class AnnouncementRepository {
  Future<List<Announcement>> active();
}

abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

/// Bitácora de actividad en un archivo plano del teléfono.
abstract class ActivityLog {
  Future<void> add(String type, String message);
  Future<List<ActivityEntry>> read();
  Future<void> clear();
  String get filePath;
}
