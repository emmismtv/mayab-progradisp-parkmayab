import 'package:flutter_test/flutter_test.dart';
import 'package:parkmayab/core/constants.dart';
import 'package:parkmayab/core/errors.dart';
import 'package:parkmayab/domain/entities/announcement.dart';
import 'package:parkmayab/domain/entities/geo_point.dart';
import 'package:parkmayab/domain/entities/parking_slot.dart';
import 'package:parkmayab/domain/entities/permit.dart';
import 'package:parkmayab/domain/entities/reservation.dart';
import 'package:parkmayab/domain/entities/vehicle.dart';
import 'package:parkmayab/domain/repositories/repositories.dart';
import 'package:parkmayab/domain/repositories/services.dart';
import 'package:parkmayab/domain/usecases/usecases.dart';

/// Dobles en memoria: demuestran que el dominio no depende de la API,
/// de SQLite ni de plugins (principio de inversión de dependencias).
class FakeReservations implements ReservationRepository {
  final created = <ReservationRequest>[];
  final photos = <int, String>{};
  final checkIns = <int>[];

  Reservation _r(int id, ReservationStatus status) => Reservation(
        id: id,
        slotId: 1,
        slotCode: 'A-01',
        floor: 1,
        wing: 'A',
        plate: 'YUC-123',
        status: status,
        lat: 21.111,
        lng: -89.6128,
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );

  @override
  Future<Reservation> create(ReservationRequest request) async {
    created.add(request);
    return _r(created.length, ReservationStatus.active);
  }

  @override
  Future<void> attachPhoto(int id, String photoFile) async => photos[id] = photoFile;

  @override
  Future<Reservation> checkIn(int id, String qr) async {
    checkIns.add(id);
    return _r(id, ReservationStatus.used);
  }

  @override
  Future<Reservation> checkOut(int id) async => _r(id, ReservationStatus.completed);
  @override
  Future<Reservation> cancel(int id) async => _r(id, ReservationStatus.cancelled);
  @override
  Future<Reservation?> current() async => null;
  @override
  Future<List<Reservation>> history({DateTime? from, DateTime? to}) async => const [];
}

class FakeVehicles implements VehicleRepository {
  final saved = <Vehicle>[];
  @override
  Future<Vehicle> create(Vehicle v) async {
    saved.add(v);
    return Vehicle(
        id: saved.length,
        plate: v.plate,
        brand: v.brand,
        model: v.model,
        color: v.color,
        year: v.year,
        isElectric: v.isElectric,
        insuranceExpires: v.insuranceExpires);
  }

  @override
  Future<Vehicle> update(Vehicle v) async => v;
  @override
  Future<void> delete(int id) async {}
  @override
  Future<List<Vehicle>> list() async => saved;
}

class FakeLog implements ActivityLog {
  final entries = <String>[];
  @override
  Future<void> add(String type, String message) async => entries.add('$type: $message');
  @override
  Future<void> clear() async => entries.clear();
  @override
  Future<List<ActivityEntry>> read() async => const [];
  @override
  String get filePath => 'memoria';
}

class FakeLocation implements LocationService {
  FakeLocation(this.meters);
  final double meters;
  @override
  Future<GeoPoint> currentPosition() async => const GeoPoint(21.11, -89.61);
  @override
  double distanceMeters(GeoPoint a, GeoPoint b) => meters;
}

Vehicle car({int id = 7, int daysOfInsurance = 30, int year = 2021, String plate = 'YUC-123-A'}) =>
    Vehicle(
      id: id,
      plate: plate,
      brand: 'Nissan',
      model: 'Versa',
      color: 'Gris',
      year: year,
      isElectric: false,
      insuranceExpires: DateTime.now().add(Duration(days: daysOfInsurance)),
    );

const freeSlot = ParkingSlot(id: 3, floor: 1, wing: 'A', number: 3, status: SlotStatus.free);
const accessibleSlot =
    ParkingSlot(id: 1, floor: 1, wing: 'A', number: 1, status: SlotStatus.free, kind: SlotKind.accessible);
const electricSlot =
    ParkingSlot(id: 9, floor: 1, wing: 'A', number: 9, status: SlotStatus.free, kind: SlotKind.electric);

Permit permit(PermitType type, PermitStatus status, {int? vehicleId}) => Permit(
      id: 1,
      type: type,
      status: status,
      vehicleId: vehicleId,
      studentName: 'Alumno',
      studentId: '00123',
      studentEmail: 'alumno@anahuac.mx',
      evidenceUrl: 'https://x/evidence',
      createdAt: DateTime.now(),
    );

class FakePermits implements PermitRepository {
  final submitted = <PermitRequest>[];
  @override
  Future<Permit> submit(PermitRequest r) async {
    submitted.add(r);
    return permit(r.type, PermitStatus.pending, vehicleId: r.vehicleId);
  }

  @override
  Future<List<Permit>> mine() async => const [];
  @override
  Future<List<Permit>> forReview(PermitStatus status) async => const [];
  @override
  Future<Permit> approve(int id, {String? note}) async => throw UnimplementedError();
  @override
  Future<Permit> reject(int id, String note) async => throw UnimplementedError();
  @override
  Map<String, String> get evidenceHeaders => const {};
}
const campus = GeoPoint(21.111, -89.6128);

void main() {
  late FakeReservations reservations;
  late FakeLog log;

  ReserveSlot reserveWith(double meters) =>
      ReserveSlot(reservations, CheckGeofence(FakeLocation(meters)), log);

  Future<Reservation> reserve(ReserveSlot useCase,
          {ParkingSlot slot = freeSlot,
          Vehicle? vehicle,
          List<Permit> permits = const [],
          bool demo = false,
          int hours = 2,
          String? photo}) =>
      useCase(
        slot: slot,
        vehicle: vehicle,
        estimatedHours: hours,
        permits: permits,
        campus: campus,
        radiusMeters: 2000,
        demo: demo,
        photoFile: photo,
      );

  setUp(() {
    reservations = FakeReservations();
    log = FakeLog();
  });

  group('ReserveSlot', () {
    test('RN-06: exige un vehículo', () {
      expect(reserve(reserveWith(100)), throwsA(isA<AppException>()));
    });

    test('RN-11: no aparta con el seguro vencido', () {
      expect(reserve(reserveWith(100), vehicle: car(daysOfInsurance: -1)),
          throwsA(isA<AppException>()));
    });

    test('RN-07: el cajón azul requiere permiso de movilidad reducida aprobado', () async {
      await expectLater(reserve(reserveWith(100), slot: accessibleSlot, vehicle: car()),
          throwsA(isA<AppException>()));
      await expectLater(
          reserve(reserveWith(100),
              slot: accessibleSlot,
              vehicle: car(),
              permits: [permit(PermitType.accessible, PermitStatus.pending)]),
          throwsA(isA<AppException>()));
      final r = await reserve(reserveWith(100),
          slot: accessibleSlot,
          vehicle: car(),
          permits: [permit(PermitType.accessible, PermitStatus.approved)]);
      expect(r.status, ReservationStatus.active);
    });

    test('RN-13: el cajón verde requiere eléctrico con permiso aprobado de ese vehículo', () async {
      final ev = Vehicle(
          id: 5,
          plate: 'EV-1234',
          brand: 'BYD',
          model: 'Dolphin',
          color: 'Blanco',
          year: 2024,
          isElectric: true,
          insuranceExpires: DateTime.now().add(const Duration(days: 60)));
      await expectLater(reserve(reserveWith(100), slot: electricSlot, vehicle: car()),
          throwsA(isA<AppException>()));
      await expectLater(
          reserve(reserveWith(100),
              slot: electricSlot,
              vehicle: ev,
              permits: [permit(PermitType.electric, PermitStatus.approved, vehicleId: 99)]),
          throwsA(isA<AppException>()));
      final r = await reserve(reserveWith(100),
          slot: electricSlot,
          vehicle: ev,
          permits: [permit(PermitType.electric, PermitStatus.approved, vehicleId: 5)]);
      expect(r.status, ReservationStatus.active);
    });

    test('RN-01: fuera de 2 km falla, salvo en modo demostración', () async {
      await expectLater(reserve(reserveWith(5000), vehicle: car()), throwsA(isA<AppException>()));
      expect(reservations.created, isEmpty);
      await reserve(reserveWith(5000), vehicle: car(), demo: true);
      expect(reservations.created.single.demo, isTrue);
    });

    test('envía GPS, horas y vehículo; guarda la foto local y escribe la bitácora', () async {
      final r = await reserve(reserveWith(300), vehicle: car(), hours: 5, photo: 'foto.jpg');
      final req = reservations.created.single;
      expect(req.vehicleId, 7);
      expect(req.estimatedHours, 5);
      expect(req.lat, 21.11);
      expect(reservations.photos[r.id], 'foto.jpg');
      expect(r.photoFile, 'foto.jpg');
      expect(log.entries.single, startsWith('reserva:'));
    });

    test('valida el rango de horas (1 a 12)', () {
      expect(reserve(reserveWith(100), vehicle: car(), hours: 13), throwsA(isA<AppException>()));
    });
  });

  group('ValidateGateQr', () {
    final active = Reservation(
      id: 9,
      slotId: 1,
      slotCode: 'A-01',
      floor: 1,
      wing: 'A',
      plate: 'YUC-123',
      status: ReservationStatus.active,
      lat: 0,
      lng: 0,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );

    test('RN-05: rechaza un QR ajeno y no llama al servidor', () async {
      await expectLater(ValidateGateQr(reservations, log)(active, 'OTRO'),
          throwsA(isA<AppException>()));
      expect(reservations.checkIns, isEmpty);
    });

    test('sin reserva no abre la pluma', () {
      expect(ValidateGateQr(reservations, log)(null, AppConstants.gateQrPayload),
          throwsA(isA<AppException>()));
    });

    test('con el QR correcto registra la entrada', () async {
      final r = await ValidateGateQr(reservations, log)(active, AppConstants.gateQrPayload);
      expect(r.status, ReservationStatus.used);
      expect(reservations.checkIns, [9]);
    });
  });

  group('RequestPermit', () {
    test('exige foto y, para eléctrico, un vehículo eléctrico', () async {
      final permits = FakePermits();
      final request = RequestPermit(permits, log);
      await expectLater(request(type: PermitType.accessible, photoFile: null),
          throwsA(isA<AppException>()));
      await expectLater(request(type: PermitType.electric, photoFile: 'doc.jpg', vehicle: car()),
          throwsA(isA<AppException>()));
      final p = await request(type: PermitType.accessible, photoFile: 'doc.jpg');
      expect(p.status, PermitStatus.pending);
      expect(permits.submitted.single.photoFile, 'doc.jpg');
    });

    test('RN-14: no duplica una solicitud pendiente', () {
      expect(
          RequestPermit(FakePermits(), log)(
              type: PermitType.accessible,
              photoFile: 'doc.jpg',
              existing: [permit(PermitType.accessible, PermitStatus.pending)]),
          throwsA(isA<AppException>()));
    });
  });

  group('SaveVehicle', () {
    test('valida placas y año antes de enviar', () async {
      final vehicles = FakeVehicles();
      final save = SaveVehicle(vehicles, log);
      await expectLater(save(car(id: 0, plate: 'X')), throwsA(isA<AppException>()));
      await expectLater(save(car(id: 0, year: 1950)), throwsA(isA<AppException>()));
      final saved = await save(car(id: 0));
      expect(saved.id, 1);
      expect(log.entries.single, contains('Registraste'));
    });
  });
}
