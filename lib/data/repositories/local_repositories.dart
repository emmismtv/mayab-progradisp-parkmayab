import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_paths.dart';
import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/geo_point.dart';
import '../../domain/repositories/repositories.dart';

/// Bitácora en un archivo plano del teléfono (formato JSON Lines):
/// una línea por evento, p. ej.
/// {"t":"2026-11-30T10:15:00.000","type":"reserva","msg":"Apartaste el cajón A-03"}
class FileActivityLog implements ActivityLog {
  File get _file => AppPaths.doc(AppConstants.activityLogFile);

  @override
  String get filePath => _file.path;

  @override
  Future<void> add(String type, String message) async {
    try {
      final line = jsonEncode({
        't': DateTime.now().toIso8601String(),
        'type': type,
        'msg': message,
      });
      await _file.writeAsString('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // La bitácora nunca debe interrumpir el flujo principal.
    }
  }

  @override
  Future<List<ActivityEntry>> read() async {
    try {
      if (!await _file.exists()) return const [];
      final lines = await _file.readAsLines();
      final entries = <ActivityEntry>[];
      for (final line in lines.where((l) => l.trim().isNotEmpty)) {
        try {
          final j = jsonDecode(line) as Map<String, dynamic>;
          entries.add(ActivityEntry(
            time: DateTime.parse(j['t'] as String),
            type: j['type'] as String,
            message: j['msg'] as String,
          ));
        } catch (_) {
          // Línea dañada: se ignora sin perder las demás.
        }
      }
      return entries.reversed.toList(); // la más reciente primero
    } catch (_) {
      throw const AppException('No se pudo leer la bitácora.');
    }
  }

  @override
  Future<void> clear() async {
    try {
      if (await _file.exists()) await _file.delete();
    } catch (_) {
      throw const AppException('No se pudo borrar la bitácora.');
    }
  }
}

/// Preferencias simples (modo demo, centro del campus) en SharedPreferences.
class PrefsSettingsRepository implements SettingsRepository {
  static const _kDemo = 'demo_mode';
  static const _kLat = 'campus_lat_v2';
  static const _kLng = 'campus_lng_v2';

  @override
  Future<AppSettings> load() async {
    final defaults = AppSettings.defaults();
    try {
      final prefs = await SharedPreferences.getInstance();
      return AppSettings(
        demoMode: prefs.getBool(_kDemo) ?? false,
        campus: GeoPoint(
          prefs.getDouble(_kLat) ?? defaults.campus.lat,
          prefs.getDouble(_kLng) ?? defaults.campus.lng,
        ),
        radiusMeters: defaults.radiusMeters,
      );
    } catch (_) {
      return defaults;
    }
  }

  @override
  Future<void> save(AppSettings s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDemo, s.demoMode);
      await prefs.setDouble(_kLat, s.campus.lat);
      await prefs.setDouble(_kLng, s.campus.lng);
    } catch (_) {
      throw const AppException('No se pudieron guardar los ajustes.');
    }
  }
}
