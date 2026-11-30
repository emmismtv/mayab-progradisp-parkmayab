import 'package:flutter/foundation.dart';

/// Estado de la comunicación con el servidor. Si la última petición falló por
/// falta de red, la app muestra los datos guardados en el teléfono.
class SyncStatus extends ChangeNotifier {
  bool offline = false;
  DateTime? lastSync;

  void markOnline() {
    lastSync = DateTime.now();
    if (offline) {
      offline = false;
      notifyListeners();
    }
  }

  void markOffline() {
    if (!offline) {
      offline = true;
      notifyListeners();
    }
  }
}
