import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/app_paths.dart';
import 'core/constants.dart';
import 'core/sync_status.dart';
import 'core/theme.dart';
import 'data/api/api_client.dart';
import 'data/api/token_store.dart';
import 'data/local/app_database.dart';
import 'data/local/local_cache.dart';
import 'data/repositories/api_repositories.dart';
import 'data/repositories/local_repositories.dart';
import 'domain/repositories/repositories.dart';
import 'domain/repositories/services.dart';
import 'domain/usecases/usecases.dart';
import 'presentation/controllers/auth_controller.dart';
import 'presentation/controllers/caa_controller.dart';
import 'presentation/controllers/parking_controller.dart';
import 'presentation/controllers/shell_controller.dart';
import 'presentation/routes.dart';
import 'services/device_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPaths.init();
  await initializeDateFormatting('es');

  // ---- Composición de dependencias (raíz de la aplicación) ----
  final sync = SyncStatus();
  final tokens = TokenStore();
  final api = ApiClient(baseUrl: AppConstants.apiBaseUrl, tokens: tokens);
  final cache = LocalCache(AppDatabase.instance);
  final ActivityLog activityLog = FileActivityLog();

  final reservations = ApiReservationRepository(api, cache, sync);
  final vehicles = ApiVehicleRepository(api, cache, sync);
  final permits = ApiPermitRepository(api, sync);
  final location = GeolocatorLocationService();
  final geofence = CheckGeofence(location);

  final auth = AuthController(ApiAuthRepository(api, tokens, cache), activityLog);
  final parking = ParkingController(
    settingsRepo: PrefsSettingsRepository(),
    slotRepo: ApiSlotRepository(api, cache, sync),
    reservationRepo: reservations,
    vehicleRepo: vehicles,
    announcementRepo: ApiAnnouncementRepository(api, sync),
    permitRepo: permits,
    activityLog: activityLog,
    location: location,
    checkGeofence: geofence,
    reserveSlot: ReserveSlot(reservations, geofence, activityLog),
    validateGateQr: ValidateGateQr(reservations, activityLog),
    closeReservation: CloseReservation(reservations, activityLog),
    saveVehicleUseCase: SaveVehicle(vehicles, activityLog),
    requestPermitUseCase: RequestPermit(permits, activityLog),
  );
  final caa = CaaController(permits, activityLog);

  // Si el servidor rechaza el token, se regresa al login.
  api.onUnauthorized = () {
    auth.sessionExpired();
    parking.reset();
  };
  auth.restore();

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: sync),
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: parking),
      ChangeNotifierProvider.value(value: caa),
      ChangeNotifierProvider(create: (_) => ShellController()),
      Provider<ActivityLog>.value(value: activityLog),
      Provider<MediaService>(create: (_) => ImagePickerMediaService()),
      Provider<SpeechService>(create: (_) => SttSpeechService()),
    ],
    child: const ParkMayabApp(),
  ));
}

class ParkMayabApp extends StatelessWidget {
  const ParkMayabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ParkMayab',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX'), Locale('es'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      initialRoute: AppRoutes.home,
      onGenerateRoute: AppRoutes.onGenerateRoute,
    );
  }
}
