import '../../core/constants.dart';
import '../../core/errors.dart';
import '../entities/geo_point.dart';
import '../entities/parking_slot.dart';
import '../entities/permit.dart';
import '../entities/reservation.dart';
import '../entities/vehicle.dart';
import '../repositories/repositories.dart';
import '../repositories/services.dart';

/// Resultado de comparar la posición del usuario contra el campus.
class GeofenceResult {
  final GeoPoint position;
  final double distanceMeters;
  final bool inside;
  const GeofenceResult(this.position, this.distanceMeters, this.inside);
}

/// Calcula qué tan cerca está el usuario del campus.
class CheckGeofence {
  final LocationService _location;
  CheckGeofence(this._location);

  Future<GeofenceResult> call({
    required GeoPoint center,
    required double radiusMeters,
  }) async {
    final pos = await _location.currentPosition();
    final d = _location.distanceMeters(pos, center);
    return GeofenceResult(pos, d, d <= radiusMeters);
  }
}

/// ¿Hay un permiso aprobado de ese tipo (y, si aplica, de ese vehículo)?
bool hasApprovedPermit(List<Permit> permits, PermitType type, {int? vehicleId}) =>
    permits.any((p) =>
        p.type == type &&
        p.status == PermitStatus.approved &&
        (type == PermitType.accessible || p.vehicleId == vehicleId));

/// Aparta un cajón. Valida en el teléfono lo que se puede validar sin red
/// (para avisar rápido) y el servidor vuelve a validar todas las reglas.
class ReserveSlot {
  final ReservationRepository _reservations;
  final CheckGeofence _geofence;
  final ActivityLog _log;
  ReserveSlot(this._reservations, this._geofence, this._log);

  Future<Reservation> call({
    required ParkingSlot slot,
    required Vehicle? vehicle,
    required int estimatedHours,
    required List<Permit> permits,
    required GeoPoint campus,
    required double radiusMeters,
    required bool demo,
    String? note,
    String? photoFile,
  }) async {
    // RN-06
    if (vehicle == null) {
      throw const AppException('Selecciona uno de tus vehículos registrados.');
    }
    // RN-11
    if (!vehicle.insuranceValid) {
      throw AppException('El seguro del vehículo ${vehicle.plate} está vencido. Actualiza la fecha.');
    }
    if (estimatedHours < 1 || estimatedHours > 12) {
      throw const AppException('El tiempo estimado debe ser de 1 a 12 horas.');
    }
    // RN-07: cajón azul solo con permiso de movilidad reducida aprobado por CAA.
    if (slot.accessible && !hasApprovedPermit(permits, PermitType.accessible)) {
      throw AppException(
          'El cajón ${slot.code} es para movilidad reducida. Solicita tu permiso a CAA.');
    }
    // RN-13: cajón verde solo con vehículo eléctrico con permiso aprobado.
    if (slot.electric) {
      if (!vehicle.isElectric) {
        throw AppException('El cajón ${slot.code} es solo para vehículos eléctricos.');
      }
      if (!hasApprovedPermit(permits, PermitType.electric, vehicleId: vehicle.id)) {
        throw AppException(
            'Tu vehículo ${vehicle.plate} aún no tiene el permiso de eléctrico aprobado por CAA.');
      }
    }
    // RN-01: el GPS se captura justo al guardar la reserva.
    final geo = await _geofence(center: campus, radiusMeters: radiusMeters);
    if (!geo.inside && !demo) {
      throw AppException(
          'Estás a ${(geo.distanceMeters / 1000).toStringAsFixed(1)} km. Debes estar a menos de 2 km del campus.');
    }

    final created = await _reservations.create(ReservationRequest(
      slotId: slot.id,
      vehicleId: vehicle.id,
      lat: geo.position.lat,
      lng: geo.position.lng,
      estimatedHours: estimatedHours,
      note: note,
      demo: demo,
    ));
    if (photoFile != null) await _reservations.attachPhoto(created.id, photoFile);
    await _log.add('reserva', 'Apartaste el cajón ${created.slotCode} (piso ${created.floor}) con ${vehicle.plate}.');
    return created.copyWith(photoFile: photoFile);
  }
}

/// Valida el QR de la pluma y registra la entrada en el servidor (RN-05).
class ValidateGateQr {
  final ReservationRepository _reservations;
  final ActivityLog _log;
  ValidateGateQr(this._reservations, this._log);

  Future<Reservation> call(Reservation? current, String raw) async {
    if (raw.trim() != AppConstants.gateQrPayload) {
      throw const AppException('Este QR no pertenece a la pluma de ParkMayab.');
    }
    if (current == null) {
      throw const AppException('No tienes una reserva activa. Aparta un lugar primero.');
    }
    if (current.status == ReservationStatus.used) {
      throw const AppException('Ya registraste tu entrada.');
    }
    final r = await _reservations.checkIn(current.id, raw.trim());
    await _log.add('entrada', 'Entraste por la pluma rumbo al cajón ${r.slotCode}.');
    return r;
  }
}

/// Cancela una reserva apartada o registra la salida si ya estaba estacionado.
class CloseReservation {
  final ReservationRepository _reservations;
  final ActivityLog _log;
  CloseReservation(this._reservations, this._log);

  Future<Reservation> call(Reservation r) async {
    if (r.status == ReservationStatus.active) {
      final done = await _reservations.cancel(r.id);
      await _log.add('cancelación', 'Cancelaste la reserva del cajón ${r.slotCode}.');
      return done;
    }
    final done = await _reservations.checkOut(r.id);
    await _log.add('salida', 'Saliste del estacionamiento (cajón ${r.slotCode}).');
    return done;
  }
}

/// Registra o edita un vehículo validando el formulario.
class SaveVehicle {
  final VehicleRepository _vehicles;
  final ActivityLog _log;
  SaveVehicle(this._vehicles, this._log);

  static final _plate = RegExp(r'^[A-Z0-9-]{5,12}$');

  Future<Vehicle> call(Vehicle v) async {
    final plate = v.plate.trim().toUpperCase();
    if (!_plate.hasMatch(plate)) {
      throw const AppException('Placas inválidas: usa de 5 a 12 letras, números o guiones.');
    }
    final maxYear = DateTime.now().year + 1;
    if (v.year < 1980 || v.year > maxYear) {
      throw AppException('El año debe estar entre 1980 y $maxYear.');
    }
    final saved = v.id == 0 ? await _vehicles.create(v) : await _vehicles.update(v);
    await _log.add('vehículo', '${v.id == 0 ? 'Registraste' : 'Actualizaste'} el vehículo ${saved.plate}.');
    return saved;
  }
}

/// Solicita a CAA un permiso para cajones exclusivos (RN-14 y RN-16).
class RequestPermit {
  final PermitRepository _permits;
  final ActivityLog _log;
  RequestPermit(this._permits, this._log);

  Future<Permit> call({
    required PermitType type,
    required String? photoFile,
    Vehicle? vehicle,
    String? note,
    List<Permit> existing = const [],
  }) async {
    if (photoFile == null) {
      throw const AppException('Adjunta la foto de tu comprobante.');
    }
    if (type == PermitType.electric) {
      if (vehicle == null) throw const AppException('Selecciona tu vehículo eléctrico.');
      if (!vehicle.isElectric) {
        throw AppException('Marca el vehículo ${vehicle.plate} como eléctrico primero.');
      }
    }
    final open = existing.where((p) =>
        p.type == type &&
        p.status != PermitStatus.rejected &&
        (type == PermitType.accessible || p.vehicleId == vehicle?.id));
    if (open.isNotEmpty) {
      throw AppException(open.first.status == PermitStatus.approved
          ? 'Ya tienes este permiso aprobado.'
          : 'Ya tienes una solicitud en revisión por CAA.');
    }
    final permit = await _permits.submit(PermitRequest(
      type: type,
      vehicleId: vehicle?.id,
      note: note,
      photoFile: photoFile,
    ));
    await _log.add('permiso', 'Enviaste a CAA la solicitud de ${permit.typeLabel.toLowerCase()}.');
    return permit;
  }
}
