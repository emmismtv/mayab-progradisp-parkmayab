import 'package:flutter/material.dart';

import '../domain/entities/parking_slot.dart';
import '../domain/entities/reservation.dart';
import '../domain/entities/vehicle.dart';
import 'screens/activity_log_screen.dart';
import 'screens/auth_screens.dart';
import 'screens/detail_screen.dart';
import 'screens/permits_screen.dart';
import 'screens/reserve_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/vehicles_screen.dart';

/// Rutas nombradas. La raíz ("/") decide entre el login y las secciones del
/// Drawer (Inicio, Lugares, Mi pase, Historial, Perfil, Vehículos); el resto
/// se apilan encima con Navigator y la transición nativa de cada plataforma.
/// Los datos viajan entre pantallas en `RouteSettings.arguments`.
class AppRoutes {
  AppRoutes._();
  static const home = '/';
  static const register = '/registro';
  static const reserve = '/reservar';
  static const scanner = '/escaner';
  static const detail = '/detalle';
  static const settings = '/ajustes';
  static const vehicleForm = '/vehiculo';
  static const activityLog = '/bitacora';
  static const permits = '/permisos';
  static const permitForm = '/permiso';
  static const caaPanel = '/caa';

  static Route<dynamic> onGenerateRoute(RouteSettings s) {
    final Widget page = switch (s.name) {
      register => const RegisterScreen(),
      reserve => ReserveScreen(slot: s.arguments as ParkingSlot),
      scanner => const ScannerScreen(),
      detail => DetailScreen(reservation: s.arguments as Reservation),
      settings => const SettingsScreen(),
      vehicleForm => VehicleFormScreen(vehicle: s.arguments as Vehicle?),
      activityLog => const ActivityLogScreen(),
      permits => const PermitsScreen(),
      permitForm => PermitFormScreen(args: s.arguments as PermitFormArgs?),
      caaPanel => const CaaPanelScreen(),
      _ => const AuthGate(),
    };
    return MaterialPageRoute(settings: s, builder: (_) => page);
  }
}
