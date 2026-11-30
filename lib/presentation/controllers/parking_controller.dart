import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/permit.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/repositories.dart';
import '../../domain/repositories/services.dart';
import '../../domain/usecases/usecases.dart';

/// Estado del estacionamiento (Provider). Orquesta casos de uso y repositorios
/// y expone los datos a las pantallas; no contiene lógica de UI ni SQL.
class ParkingController extends ChangeNotifier {
  ParkingController({
    required this.settingsRepo,
    required this.slotRepo,
    required this.reservationRepo,
    required this.vehicleRepo,
    required this.announcementRepo,
    required this.permitRepo,
    required this.activityLog,
    required this.location,
    required this.checkGeofence,
    required this.reserveSlot,
    required this.validateGateQr,
    required this.closeReservation,
    required this.saveVehicleUseCase,
    required this.requestPermitUseCase,
  });

  final SettingsRepository settingsRepo;
  final SlotRepository slotRepo;
  final ReservationRepository reservationRepo;
  final VehicleRepository vehicleRepo;
  final AnnouncementRepository announcementRepo;
  final PermitRepository permitRepo;
  final ActivityLog activityLog;
  final LocationService location;
  final CheckGeofence checkGeofence;
  final ReserveSlot reserveSlot;
  final ValidateGateQr validateGateQr;
  final CloseReservation closeReservation;
  final SaveVehicle saveVehicleUseCase;
  final RequestPermit requestPermitUseCase;

  AppSettings settings = AppSettings.defaults();
  GeofenceResult? geofence;
  String? locationError;
  bool locating = false;
  Reservation? current;
  List<Vehicle> vehicles = const [];
  List<Announcement> announcements = const [];
  List<Permit> permits = const [];
  Future<List<Permit>> permitsFuture = Future.value(const []);

  /// Rango del filtro del historial (null = todo).
  DateTimeRange? historyRange;

  // Futures que consumen los FutureBuilder. Se recrean cuando cambian los datos.
  Future<List<Reservation>> historyFuture = Future.value(const []);
  Future<List<FloorSummary>> summaryFuture = Future.value(const []);
  Future<List<Vehicle>> vehiclesFuture = Future.value(const []);
  final Map<int, Future<List<ParkingSlot>>> _floorFutures = {};

  /// Último dato conocido de cada piso (evita parpadeos al actualizar en vivo).
  final Map<int, List<ParkingSlot>> _lastSlots = {};
  List<FloorSummary>? lastSummary;
  DateTime? liveUpdatedAt;

  bool get canReserve => settings.demoMode || (geofence?.inside ?? false);

  /// Se llama al iniciar sesión.
  Future<void> start() async {
    settings = await settingsRepo.load();
    notifyListeners();
    await Future.wait([
      refreshReservation(),
      loadVehicles(),
      loadAnnouncements(),
      loadPermits(),
    ].map((f) => f.catchError((_) {})));
    await refreshLocation();
  }

  /// Se llama al cerrar sesión.
  void reset() {
    current = null;
    vehicles = const [];
    permits = const [];
    permitsFuture = Future.value(const []);
    historyRange = null;
    historyFuture = Future.value(const []);
    _floorFutures.clear();
    _lastSlots.clear();
    lastSummary = null;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    await Future.wait([
      refreshReservation(),
      loadVehicles(),
      loadAnnouncements(),
      loadPermits(),
      refreshLocation(),
    ].map((f) => f.catchError((_) {})));
  }

  Future<void> refreshLocation() async {
    locating = true;
    locationError = null;
    notifyListeners();
    try {
      geofence = await checkGeofence(center: settings.campus, radiusMeters: settings.radiusMeters);
    } on AppException catch (e) {
      locationError = e.message;
    } catch (_) {
      locationError = 'No se pudo obtener tu ubicación.';
    }
    locating = false;
    notifyListeners();
  }

  /// Vuelve a pedir al servidor la reserva vigente, el historial y la ocupación.
  Future<void> refreshReservation() async {
    _floorFutures.clear();
    summaryFuture = _loadSummary();
    historyFuture = reservationRepo.history(from: historyRange?.start, to: historyRange?.end);
    try {
      current = await reservationRepo.current();
    } on AppException {
      // Se conserva el último valor conocido.
    }
    notifyListeners();
  }

  // ------------------------------------------------------- disponibilidad
  Future<List<FloorSummary>> _loadSummary() async {
    final s = await slotRepo.summary();
    lastSummary = s;
    return s;
  }

  Future<List<ParkingSlot>> _loadFloor(int floor) async {
    final list = await slotRepo.byFloor(floor);
    _lastSlots[floor] = list;
    liveUpdatedAt = DateTime.now();
    return list;
  }

  Future<List<ParkingSlot>> floorFuture(int floor) =>
      _floorFutures[floor] ??= _loadFloor(floor);

  List<ParkingSlot>? lastSlots(int floor) => _lastSlots[floor];

  /// Actualización en vivo: la llama la pantalla Lugares cada 5 segundos.
  Future<void> pollFloor(int floor) async {
    final next = _loadFloor(floor);
    _floorFutures[floor] = next;
    try {
      await next;
      summaryFuture = _loadSummary();
      // Si mi reserva cambió (p. ej. expiró), se refresca.
      final mine = _lastSlots[floor]?.where((s) => s.mine).isNotEmpty ?? false;
      if (current != null && current!.floor == floor && !mine) {
        current = await reservationRepo.current();
      }
    } catch (_) {
      // Sin red: se mantiene el último dato.
    }
    notifyListeners();
  }

  // -------------------------------------------------------------- reservas
  Future<Reservation> reserve({
    required ParkingSlot slot,
    required Vehicle? vehicle,
    required int estimatedHours,
    String? note,
    String? photoFile,
  }) async {
    final r = await reserveSlot(
      slot: slot,
      vehicle: vehicle,
      estimatedHours: estimatedHours,
      permits: permits,
      campus: settings.campus,
      radiusMeters: settings.radiusMeters,
      demo: settings.demoMode,
      note: note,
      photoFile: photoFile,
    );
    current = r;
    await refreshReservation();
    return r;
  }

  Future<void> validateQr(String raw) async {
    current = await validateGateQr(current, raw);
    await refreshReservation();
  }

  Future<void> closeCurrent(Reservation r) async {
    await closeReservation(r);
    current = null;
    await refreshReservation();
  }

  void setHistoryRange(DateTimeRange? range) {
    historyRange = range;
    historyFuture = reservationRepo.history(from: range?.start, to: range?.end);
    notifyListeners();
  }

  // ------------------------------------------------------------- vehículos
  Future<void> loadVehicles() async {
    vehiclesFuture = vehicleRepo.list();
    notifyListeners();
    try {
      vehicles = await vehiclesFuture;
    } on AppException {
      vehicles = const [];
    }
    notifyListeners();
  }

  Future<Vehicle> saveVehicle(Vehicle v) async {
    final saved = await saveVehicleUseCase(v);
    await loadVehicles();
    return saved;
  }

  Future<void> deleteVehicle(Vehicle v) async {
    await vehicleRepo.delete(v.id);
    await activityLog.add('vehículo', 'Borraste el vehículo ${v.plate}.');
    await loadVehicles();
  }

  // -------------------------------------------------------------- permisos
  Future<void> loadPermits() async {
    permitsFuture = permitRepo.mine();
    notifyListeners();
    try {
      permits = await permitsFuture;
    } on AppException {
      // Se conserva lo último conocido.
    }
    notifyListeners();
  }

  /// Estado del permiso para un tipo (y vehículo): null si nunca lo pidió.
  Permit? permitFor(PermitType type, {int? vehicleId}) {
    final list = permits.where((p) =>
        p.type == type && (type == PermitType.accessible || p.vehicleId == vehicleId));
    if (list.isEmpty) return null;
    // Prioridad: aprobado > pendiente > rechazado (más reciente).
    for (final status in [PermitStatus.approved, PermitStatus.pending, PermitStatus.rejected]) {
      final match = list.where((p) => p.status == status);
      if (match.isNotEmpty) return match.first;
    }
    return list.first;
  }

  bool canUse(ParkingSlot slot) {
    if (slot.accessible) return hasApprovedPermit(permits, PermitType.accessible);
    if (slot.electric) {
      return vehicles.any((v) =>
          v.isElectric && hasApprovedPermit(permits, PermitType.electric, vehicleId: v.id));
    }
    return true;
  }

  Future<Permit> requestPermit({
    required PermitType type,
    required String? photoFile,
    Vehicle? vehicle,
    String? note,
  }) async {
    final p = await requestPermitUseCase(
        type: type, photoFile: photoFile, vehicle: vehicle, note: note, existing: permits);
    await loadPermits();
    return p;
  }

  // ---------------------------------------------------------------- avisos
  Future<void> loadAnnouncements() async {
    try {
      announcements = await announcementRepo.active();
    } on AppException {
      announcements = const [];
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- ajustes
  Future<void> setDemoMode(bool value) async {
    settings = settings.copyWith(demoMode: value);
    await settingsRepo.save(settings);
    notifyListeners();
  }

  /// Usa la ubicación actual como centro del campus (calibración).
  Future<void> calibrateCampusHere() async {
    final pos = await location.currentPosition();
    settings = settings.copyWith(campus: pos);
    await settingsRepo.save(settings);
    await refreshLocation();
  }
}
