/// Tipo de permiso para cajones exclusivos.
enum PermitType { accessible, electric }

enum PermitStatus { pending, approved, rejected }

/// Solicitud de permiso que revisa el personal de CAA.
class Permit {
  final int id;
  final PermitType type;
  final PermitStatus status;
  final int? vehicleId;
  final String? vehiclePlate;
  final String? vehicleLabel;
  final String? note;
  final String? reviewNote;
  final String? reviewerName;
  final String studentName;
  final String studentId;
  final String studentEmail;

  /// URL completa de la foto del comprobante (requiere el token de sesión).
  final String evidenceUrl;
  final DateTime createdAt;
  final DateTime? reviewedAt;

  const Permit({
    required this.id,
    required this.type,
    required this.status,
    this.vehicleId,
    this.vehiclePlate,
    this.vehicleLabel,
    this.note,
    this.reviewNote,
    this.reviewerName,
    required this.studentName,
    required this.studentId,
    required this.studentEmail,
    required this.evidenceUrl,
    required this.createdAt,
    this.reviewedAt,
  });

  String get typeLabel =>
      type == PermitType.accessible ? 'Movilidad reducida' : 'Vehículo eléctrico';
}

/// Datos del formulario "Solicitar permiso".
class PermitRequest {
  final PermitType type;
  final int? vehicleId;
  final String? note;

  /// Foto del comprobante (nombre de archivo en el teléfono).
  final String photoFile;

  const PermitRequest({
    required this.type,
    this.vehicleId,
    this.note,
    required this.photoFile,
  });
}
