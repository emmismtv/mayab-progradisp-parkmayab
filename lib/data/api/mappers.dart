import '../../domain/entities/announcement.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/entities/vehicle.dart';

/// Conversión entre el JSON de la API y las entidades del dominio.
class ApiMappers {
  ApiMappers._();

  static DateTime _date(dynamic v) => DateTime.parse(v as String).toLocal();
  static DateTime? _dateOrNull(dynamic v) => v == null ? null : _date(v);

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String ymd(DateTime d) => _ymd(d);

  static UserProfile user(Map<String, dynamic> j) => UserProfile(
        id: j['id'] as int,
        name: j['name'] as String,
        studentId: j['studentId'] as String,
        email: j['email'] as String,
      );

  static SlotStatus _slotStatus(String s) => switch (s) {
        'occupied' => SlotStatus.occupied,
        'reserved' => SlotStatus.reserved,
        _ => SlotStatus.free,
      };

  static ParkingSlot slot(Map<String, dynamic> j) => ParkingSlot(
        id: j['id'] as int,
        floor: j['floor'] as int,
        wing: j['wing'] as String,
        number: j['number'] as int,
        status: _slotStatus(j['status'] as String),
        accessible: j['accessible'] as bool? ?? false,
        mine: j['mine'] as bool? ?? false,
      );

  static FloorSummary summary(Map<String, dynamic> j) =>
      FloorSummary(floor: j['floor'] as int, free: j['free'] as int, total: j['total'] as int);

  static Reservation reservation(Map<String, dynamic> j) => Reservation(
        id: j['id'] as int,
        slotId: j['slotId'] as int,
        slotCode: j['slotCode'] as String,
        floor: j['floor'] as int,
        wing: j['wing'] as String,
        accessible: j['accessible'] as bool? ?? false,
        vehicleId: j['vehicleId'] as int?,
        plate: j['plate'] as String,
        status: ReservationStatus.values.byName(j['status'] as String),
        estimatedHours: j['estimatedHours'] as int? ?? 2,
        needsAccessible: j['needsAccessible'] as bool? ?? false,
        note: j['note'] as String?,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        distanceM: j['distanceM'] as int? ?? 0,
        createdAt: _date(j['createdAt']),
        expiresAt: _date(j['expiresAt']),
        checkedInAt: _dateOrNull(j['checkedInAt']),
        checkedOutAt: _dateOrNull(j['checkedOutAt']),
      );

  static Map<String, dynamic> reservationRequest(ReservationRequest r) => {
        'slotId': r.slotId,
        'vehicleId': r.vehicleId,
        'lat': r.lat,
        'lng': r.lng,
        'estimatedHours': r.estimatedHours,
        'needsAccessible': r.needsAccessible,
        if (r.note != null && r.note!.trim().isNotEmpty) 'note': r.note!.trim(),
        'demo': r.demo,
      };

  static Vehicle vehicle(Map<String, dynamic> j) => Vehicle(
        id: j['id'] as int,
        plate: j['plate'] as String,
        brand: j['brand'] as String,
        model: j['model'] as String,
        color: j['color'] as String,
        year: j['year'] as int,
        isElectric: j['isElectric'] as bool? ?? false,
        insuranceExpires: DateTime.parse(j['insuranceExpires'] as String),
      );

  static Map<String, dynamic> vehicleBody(Vehicle v) => {
        'plate': v.plate.trim().toUpperCase(),
        'brand': v.brand.trim(),
        'model': v.model.trim(),
        'color': v.color.trim(),
        'year': v.year,
        'isElectric': v.isElectric,
        'insuranceExpires': _ymd(v.insuranceExpires),
      };

  static Announcement announcement(Map<String, dynamic> j, String? Function(String?) resolve) =>
      Announcement(
        id: j['id'] as int,
        title: j['title'] as String,
        body: j['body'] as String,
        imageUrl: resolve(j['imageUrl'] as String?),
        category: j['category'] as String? ?? 'info',
      );
}
