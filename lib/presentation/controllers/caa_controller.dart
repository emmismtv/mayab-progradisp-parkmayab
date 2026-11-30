import 'package:flutter/foundation.dart';

import '../../domain/entities/permit.dart';
import '../../domain/repositories/repositories.dart';

/// Panel del personal de CAA: revisar, aprobar o rechazar solicitudes.
class CaaController extends ChangeNotifier {
  CaaController(this._permits, this._log);
  final PermitRepository _permits;
  final ActivityLog _log;

  PermitStatus filter = PermitStatus.pending;
  Future<List<Permit>> future = Future.value(const []);

  Map<String, String> get evidenceHeaders => _permits.evidenceHeaders;

  void load([PermitStatus? status]) {
    filter = status ?? filter;
    future = _permits.forReview(filter);
    notifyListeners();
  }

  Future<void> approve(Permit p, {String? note}) async {
    await _permits.approve(p.id, note: note);
    await _log.add('CAA', 'Aprobaste el permiso de ${p.typeLabel.toLowerCase()} de ${p.studentName}.');
    load();
  }

  Future<void> reject(Permit p, String note) async {
    await _permits.reject(p.id, note);
    await _log.add('CAA', 'Rechazaste el permiso de ${p.typeLabel.toLowerCase()} de ${p.studentName}.');
    load();
  }
}
