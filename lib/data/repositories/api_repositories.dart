import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_paths.dart';

import '../../core/errors.dart';
import '../../core/sync_status.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/permit.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/repositories.dart';
import '../api/api_client.dart';
import '../api/mappers.dart';
import '../api/token_store.dart';
import '../local/local_cache.dart';

/// Lee del servidor y guarda una copia local. Si no hay red, responde con la
/// copia local y marca la app como "sin conexión".
mixin _CacheFallback {
  SyncStatus get sync;

  Future<T> fromServer<T>(Future<T> Function() remote, Future<T> Function() cached) async {
    try {
      final value = await remote();
      sync.markOnline();
      return value;
    } on NetworkException {
      sync.markOffline();
      return cached();
    }
  }

  /// Las escrituras sí necesitan red: si falla, se informa al alumno.
  Future<T> write<T>(Future<T> Function() remote) async {
    try {
      final value = await remote();
      sync.markOnline();
      return value;
    } on NetworkException {
      sync.markOffline();
      rethrow;
    }
  }
}

// ------------------------------------------------------------------ Sesión
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._api, this._tokens, this._cache);
  final ApiClient _api;
  final TokenStore _tokens;
  final LocalCache _cache;

  String _photoKey(int userId) => 'profile_photo_$userId';

  Future<UserProfile> _withPhoto(UserProfile user) async {
    final prefs = await SharedPreferences.getInstance();
    return user.copyWith(photoFile: prefs.getString(_photoKey(user.id)));
  }

  Map<String, dynamic> _userJson(UserProfile u) =>
      {'id': u.id, 'name': u.name, 'studentId': u.studentId, 'email': u.email, 'role': u.role};

  @override
  Future<UserProfile?> restoreSession() async {
    await _tokens.load();
    if (_tokens.token == null) return null;
    try {
      final user = ApiMappers.user(await _api.get('/me') as Map<String, dynamic>);
      await _tokens.saveUser(_userJson(user));
      return await _withPhoto(user);
    } on NetworkException {
      // Sin red: se usa el alumno guardado para entrar en modo sin conexión.
      final cached = await _tokens.cachedUser();
      return cached == null ? null : _withPhoto(ApiMappers.user(cached));
    } on SessionExpiredException {
      await logout();
      return null;
    }
  }

  Future<UserProfile> _signIn(Map<String, dynamic> body) async {
    final user = ApiMappers.user(body['user'] as Map<String, dynamic>);
    await _cache.clear(); // por si antes entró otra cuenta
    await _tokens.save(body['token'] as String, _userJson(user));
    return _withPhoto(user);
  }

  @override
  Future<UserProfile> login(String email, String password) async {
    final body = await _api.post('/auth/login', {'email': email.trim(), 'password': password});
    return _signIn(body as Map<String, dynamic>);
  }

  @override
  Future<UserProfile> register(RegisterRequest r) async {
    final body = await _api.post('/auth/register', {
      'name': r.name.trim(),
      'studentId': r.studentId.trim(),
      'email': r.email.trim(),
      'password': r.password,
    });
    return _signIn(body as Map<String, dynamic>);
  }

  @override
  Future<void> logout() async {
    await _tokens.clear();
    await _cache.clear();
  }

  @override
  Future<UserProfile> setPhoto(UserProfile user, String photoFile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_photoKey(user.id), photoFile);
    return user.copyWith(photoFile: photoFile);
  }
}

// ----------------------------------------------------------------- Cajones
class ApiSlotRepository with _CacheFallback implements SlotRepository {
  ApiSlotRepository(this._api, this._cache, this.sync);
  final ApiClient _api;
  final LocalCache _cache;
  @override
  final SyncStatus sync;

  @override
  Future<List<ParkingSlot>> byFloor(int floor) => fromServer(() async {
        final list = (await _api.get('/slots', query: {'floor': '$floor'}) as List)
            .map((j) => ApiMappers.slot(j as Map<String, dynamic>))
            .toList();
        await _cache.saveSlots(floor, list);
        return list;
      }, () => _cache.slotsByFloor(floor));

  @override
  Future<List<FloorSummary>> summary() => fromServer(() async {
        return (await _api.get('/slots/summary') as List)
            .map((j) => ApiMappers.summary(j as Map<String, dynamic>))
            .toList();
      }, _cache.summary);
}

// ----------------------------------------------------------------- Reservas
class ApiReservationRepository with _CacheFallback implements ReservationRepository {
  ApiReservationRepository(this._api, this._cache, this.sync);
  final ApiClient _api;
  final LocalCache _cache;
  @override
  final SyncStatus sync;

  Future<Reservation> _save(dynamic json) async {
    final r = ApiMappers.reservation(json as Map<String, dynamic>);
    return (await _cache.saveReservations([r])).first;
  }

  @override
  Future<Reservation?> current() => fromServer(() async {
        final json = await _api.get('/reservations/current');
        return json == null ? null : _save(json);
      }, _cache.currentReservation);

  @override
  Future<List<Reservation>> history({DateTime? from, DateTime? to}) => fromServer(() async {
        final query = {
          if (from != null) 'from': ApiMappers.ymd(from),
          if (to != null) 'to': ApiMappers.ymd(to),
        };
        final list = (await _api.get('/reservations', query: query) as List)
            .map((j) => ApiMappers.reservation(j as Map<String, dynamic>))
            .toList();
        return _cache.saveReservations(list);
      }, () => _cache.reservations(from: from, to: to));

  @override
  Future<Reservation> create(ReservationRequest request) =>
      write(() async => _save(await _api.post('/reservations', ApiMappers.reservationRequest(request))));

  @override
  Future<Reservation> checkIn(int id, String qr) =>
      write(() async => _save(await _api.post('/reservations/$id/checkin', {'qr': qr})));

  @override
  Future<Reservation> checkOut(int id) =>
      write(() async => _save(await _api.post('/reservations/$id/checkout')));

  @override
  Future<Reservation> cancel(int id) =>
      write(() async => _save(await _api.delete('/reservations/$id')));

  @override
  Future<void> attachPhoto(int id, String photoFile) => _cache.setReservationPhoto(id, photoFile);
}

// --------------------------------------------------------------- Vehículos
class ApiVehicleRepository with _CacheFallback implements VehicleRepository {
  ApiVehicleRepository(this._api, this._cache, this.sync);
  final ApiClient _api;
  final LocalCache _cache;
  @override
  final SyncStatus sync;

  @override
  Future<List<Vehicle>> list() => fromServer(() async {
        final list = (await _api.get('/vehicles') as List)
            .map((j) => ApiMappers.vehicle(j as Map<String, dynamic>))
            .toList();
        await _cache.saveVehicles(list);
        return list;
      }, _cache.vehicles);

  @override
  Future<Vehicle> create(Vehicle v) => write(() async =>
      ApiMappers.vehicle(await _api.post('/vehicles', ApiMappers.vehicleBody(v)) as Map<String, dynamic>));

  @override
  Future<Vehicle> update(Vehicle v) => write(() async => ApiMappers.vehicle(
      await _api.put('/vehicles/${v.id}', ApiMappers.vehicleBody(v)) as Map<String, dynamic>));

  @override
  Future<void> delete(int id) => write(() => _api.delete('/vehicles/$id'));
}

// ---------------------------------------------------------------- Permisos
class ApiPermitRepository with _CacheFallback implements PermitRepository {
  ApiPermitRepository(this._api, this.sync);
  final ApiClient _api;
  @override
  final SyncStatus sync;

  List<Permit> _list(dynamic json) => (json as List)
      .map((j) => ApiMappers.permit(j as Map<String, dynamic>, _api.resolve))
      .toList();

  @override
  Map<String, String> get evidenceHeaders => _api.authHeaders;

  @override
  Future<List<Permit>> mine() => write(() async => _list(await _api.get('/permits')));

  /// Envía la foto del comprobante codificada en base64 dentro del JSON.
  @override
  Future<Permit> submit(PermitRequest r) => write(() async {
        final file = AppPaths.photo(r.photoFile);
        final bytes = await file.readAsBytes();
        final json = await _api.post('/permits', {
          'type': r.type.name,
          if (r.vehicleId != null) 'vehicleId': r.vehicleId,
          if (r.note != null && r.note!.trim().isNotEmpty) 'note': r.note!.trim(),
          'evidence': base64Encode(bytes),
          'evidenceMime': r.photoFile.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg',
        });
        return ApiMappers.permit(json as Map<String, dynamic>, _api.resolve);
      });

  @override
  Future<List<Permit>> forReview(PermitStatus status) =>
      write(() async => _list(await _api.get('/caa/permits', query: {'status': status.name})));

  @override
  Future<Permit> approve(int id, {String? note}) => write(() async => ApiMappers.permit(
      await _api.post('/caa/permits/$id/approve', {if (note != null) 'note': note})
          as Map<String, dynamic>,
      _api.resolve));

  @override
  Future<Permit> reject(int id, String note) => write(() async => ApiMappers.permit(
      await _api.post('/caa/permits/$id/reject', {'note': note}) as Map<String, dynamic>,
      _api.resolve));
}

// ------------------------------------------------------------------ Avisos
class ApiAnnouncementRepository with _CacheFallback implements AnnouncementRepository {
  ApiAnnouncementRepository(this._api, this.sync);
  final ApiClient _api;
  @override
  final SyncStatus sync;

  @override
  Future<List<Announcement>> active() => fromServer(() async {
        return (await _api.get('/announcements') as List)
            .map((j) => ApiMappers.announcement(j as Map<String, dynamic>, _api.resolve))
            .toList();
      }, () async => const <Announcement>[]);
}
