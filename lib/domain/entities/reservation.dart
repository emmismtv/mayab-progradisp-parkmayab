/// Ciclo de vida de una reserva:
/// active -> used (entró por la pluma) -> completed (salió)
/// active -> expired | cancelled
enum ReservationStatus { active, used, completed, expired, cancelled }

/// Una reserva de cajón. Los datos vienen del servidor; la foto del vehículo
/// se queda guardada solo en el teléfono.
class Reservation {
  final int id;
  final int slotId;
  final String slotCode;
  final int floor;
  final String wing;
  final bool accessible;
  final int? vehicleId;
  final String plate;
  final ReservationStatus status;
  final int estimatedHours;
  final bool needsAccessible;
  final String? note;
  final double lat;
  final double lng;
  final int distanceM;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;

  /// Solo el nombre del archivo; ver [AppPaths]. Vive en la base local.
  final String? photoFile;

  const Reservation({
    required this.id,
    required this.slotId,
    required this.slotCode,
    required this.floor,
    required this.wing,
    this.accessible = false,
    this.vehicleId,
    required this.plate,
    required this.status,
    this.estimatedHours = 2,
    this.needsAccessible = false,
    this.note,
    required this.lat,
    required this.lng,
    this.distanceM = 0,
    required this.createdAt,
    required this.expiresAt,
    this.checkedInAt,
    this.checkedOutAt,
    this.photoFile,
  });

  bool get isExpired =>
      status == ReservationStatus.active && DateTime.now().isAfter(expiresAt);

  /// Reserva vigente (aún no termina su ciclo).
  bool get isCurrent =>
      status == ReservationStatus.active || status == ReservationStatus.used;

  Reservation copyWith({ReservationStatus? status, String? photoFile}) =>
      Reservation(
        id: id,
        slotId: slotId,
        slotCode: slotCode,
        floor: floor,
        wing: wing,
        accessible: accessible,
        vehicleId: vehicleId,
        plate: plate,
        status: status ?? this.status,
        estimatedHours: estimatedHours,
        needsAccessible: needsAccessible,
        note: note,
        lat: lat,
        lng: lng,
        distanceM: distanceM,
        createdAt: createdAt,
        expiresAt: expiresAt,
        checkedInAt: checkedInAt,
        checkedOutAt: checkedOutAt,
        photoFile: photoFile ?? this.photoFile,
      );
}

/// Datos que el alumno captura en el formulario de nueva reserva.
class ReservationRequest {
  final int slotId;
  final int vehicleId;
  final double lat;
  final double lng;
  final int estimatedHours;
  final bool needsAccessible;
  final String? note;
  final bool demo;

  const ReservationRequest({
    required this.slotId,
    required this.vehicleId,
    required this.lat,
    required this.lng,
    required this.estimatedHours,
    required this.needsAccessible,
    this.note,
    this.demo = false,
  });
}
