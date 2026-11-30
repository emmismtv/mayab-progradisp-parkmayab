import 'package:sqflite/sqflite.dart';

import '../../core/errors.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/entities/vehicle.dart';
import '../api/mappers.dart';
import 'app_database.dart';

/// Acceso a las tablas locales (SQLite). Cada operación va dentro de un
/// try-catch que traduce los errores técnicos a [AppException].
class LocalCache {
  LocalCache(this._helper);
  final AppDatabase _helper;

  Future<T> _guard<T>(Future<T> Function(Database db) action, String message) async {
    try {
      return await action(await _helper.database);
    } on DatabaseException {
      throw AppException(message);
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(message);
    }
  }

  // ---------------------------------------------------------------- slots
  Future<void> saveSlots(int floor, List<ParkingSlot> slots) => _guard((db) async {
        final batch = db.batch()..delete('slots', where: 'floor = ?', whereArgs: [floor]);
        for (final s in slots) {
          batch.insert('slots', {
            'id': s.id,
            'floor': s.floor,
            'wing': s.wing,
            'number': s.number,
            'status': s.status.index,
            'kind': s.kind.index,
            'mine': s.mine ? 1 : 0,
          });
        }
        await batch.commit(noResult: true);
      }, 'No se pudieron guardar los cajones en el teléfono.');

  Future<List<ParkingSlot>> slotsByFloor(int floor) => _guard((db) async {
        final rows = await db.query('slots',
            where: 'floor = ?', whereArgs: [floor], orderBy: 'wing, number');
        return rows
            .map((r) => ParkingSlot(
                  id: r['id'] as int,
                  floor: r['floor'] as int,
                  wing: r['wing'] as String,
                  number: r['number'] as int,
                  status: SlotStatus.values[r['status'] as int],
                  kind: SlotKind.values[r['kind'] as int],
                  mine: r['mine'] == 1,
                ))
            .toList();
      }, 'No se pudieron leer los cajones guardados.');

  Future<List<FloorSummary>> summary() => _guard((db) async {
        final rows = await db.rawQuery(
            'SELECT floor, COUNT(*) AS total, SUM(CASE WHEN status = 0 THEN 1 ELSE 0 END) AS free '
            'FROM slots GROUP BY floor ORDER BY floor');
        return rows
            .map((r) => FloorSummary(
                floor: r['floor'] as int, free: (r['free'] as int?) ?? 0, total: r['total'] as int))
            .toList();
      }, 'No se pudo leer la disponibilidad guardada.');

  // --------------------------------------------------------- reservations
  Map<String, Object?> _reservationRow(Reservation r) => {
        'id': r.id,
        'slot_id': r.slotId,
        'slot_code': r.slotCode,
        'floor': r.floor,
        'wing': r.wing,
        'slot_kind': r.slotKind.index,
        'vehicle_id': r.vehicleId,
        'plate': r.plate,
        'status': r.status.index,
        'estimated_hours': r.estimatedHours,
        'needs_accessible': r.needsAccessible ? 1 : 0,
        'note': r.note,
        'lat': r.lat,
        'lng': r.lng,
        'distance_m': r.distanceM,
        'created_at': r.createdAt.millisecondsSinceEpoch,
        'expires_at': r.expiresAt.millisecondsSinceEpoch,
        'checked_in_at': r.checkedInAt?.millisecondsSinceEpoch,
        'checked_out_at': r.checkedOutAt?.millisecondsSinceEpoch,
      };

  DateTime? _ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

  Reservation _reservation(Map<String, Object?> r) => Reservation(
        id: r['id'] as int,
        slotId: r['slot_id'] as int,
        slotCode: r['slot_code'] as String,
        floor: r['floor'] as int,
        wing: r['wing'] as String,
        slotKind: SlotKind.values[r['slot_kind'] as int],
        vehicleId: r['vehicle_id'] as int?,
        plate: r['plate'] as String,
        status: ReservationStatus.values[r['status'] as int],
        estimatedHours: r['estimated_hours'] as int,
        needsAccessible: r['needs_accessible'] == 1,
        note: r['note'] as String?,
        lat: (r['lat'] as num).toDouble(),
        lng: (r['lng'] as num).toDouble(),
        distanceM: r['distance_m'] as int,
        createdAt: _ms(r['created_at'])!,
        expiresAt: _ms(r['expires_at'])!,
        checkedInAt: _ms(r['checked_in_at']),
        checkedOutAt: _ms(r['checked_out_at']),
        photoFile: r['photo_file'] as String?,
      );

  /// Guarda (o actualiza) reservas del servidor sin borrar la foto local.
  Future<List<Reservation>> saveReservations(List<Reservation> list) => _guard((db) async {
        final batch = db.batch();
        for (final r in list) {
          final row = _reservationRow(r);
          batch.rawInsert(
            'INSERT INTO reservations (${row.keys.join(', ')}) VALUES (${List.filled(row.length, '?').join(', ')}) '
            'ON CONFLICT(id) DO UPDATE SET ${row.keys.where((k) => k != 'id').map((k) => '$k = excluded.$k').join(', ')}',
            row.values.toList(),
          );
        }
        await batch.commit(noResult: true);
        if (list.isEmpty) return list;
        final rows = await db.query('reservations',
            columns: ['id', 'photo_file'],
            where: 'id IN (${List.filled(list.length, '?').join(', ')})',
            whereArgs: list.map((r) => r.id).toList());
        final photos = {for (final r in rows) r['id'] as int: r['photo_file'] as String?};
        return list.map((r) => r.copyWith(photoFile: photos[r.id])).toList();
      }, 'No se pudo guardar el historial en el teléfono.');

  Future<List<Reservation>> reservations({DateTime? from, DateTime? to}) => _guard((db) async {
        final where = <String>[];
        final args = <Object>[];
        if (from != null) {
          where.add('created_at >= ?');
          args.add(DateTime(from.year, from.month, from.day).millisecondsSinceEpoch);
        }
        if (to != null) {
          where.add('created_at < ?');
          args.add(DateTime(to.year, to.month, to.day + 1).millisecondsSinceEpoch);
        }
        final rows = await db.query('reservations',
            where: where.isEmpty ? null : where.join(' AND '),
            whereArgs: args,
            orderBy: 'created_at DESC');
        return rows.map(_reservation).toList();
      }, 'No se pudo leer el historial guardado.');

  Future<Reservation?> currentReservation() => _guard((db) async {
        final rows = await db.query('reservations',
            where: 'status IN (?, ?)',
            whereArgs: [ReservationStatus.active.index, ReservationStatus.used.index],
            orderBy: 'created_at DESC',
            limit: 1);
        return rows.isEmpty ? null : _reservation(rows.first);
      }, 'No se pudo leer tu reserva guardada.');

  Future<void> setReservationPhoto(int id, String photoFile) => _guard((db) async {
        await db.update('reservations', {'photo_file': photoFile},
            where: 'id = ?', whereArgs: [id]);
      }, 'No se pudo guardar la foto de la reserva.');

  // -------------------------------------------------------------- vehicles
  Future<void> saveVehicles(List<Vehicle> list) => _guard((db) async {
        final batch = db.batch()..delete('vehicles');
        for (final v in list) {
          batch.insert('vehicles', {
            'id': v.id,
            'plate': v.plate,
            'brand': v.brand,
            'model': v.model,
            'color': v.color,
            'year': v.year,
            'is_electric': v.isElectric ? 1 : 0,
            'insurance_expires': ApiMappers.ymd(v.insuranceExpires),
          });
        }
        await batch.commit(noResult: true);
      }, 'No se pudieron guardar tus vehículos en el teléfono.');

  Future<List<Vehicle>> vehicles() => _guard((db) async {
        final rows = await db.query('vehicles', orderBy: 'id');
        return rows
            .map((r) => Vehicle(
                  id: r['id'] as int,
                  plate: r['plate'] as String,
                  brand: r['brand'] as String,
                  model: r['model'] as String,
                  color: r['color'] as String,
                  year: r['year'] as int,
                  isElectric: r['is_electric'] == 1,
                  insuranceExpires: DateTime.parse(r['insurance_expires'] as String),
                ))
            .toList();
      }, 'No se pudieron leer tus vehículos guardados.');

  /// Borra la copia local (al cerrar sesión).
  Future<void> clear() => _guard((db) async {
        await db.delete('slots');
        await db.delete('reservations');
        await db.delete('vehicles');
      }, 'No se pudieron borrar los datos del teléfono.');
}
