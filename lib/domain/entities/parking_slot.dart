enum SlotStatus { free, occupied, reserved }

/// Cajón de estacionamiento del edificio (su estado lo calcula el servidor).
class ParkingSlot {
  final int id;
  final int floor;
  final String wing;
  final int number;
  final SlotStatus status;

  /// Cajón para personas con movilidad reducida (RN-07).
  final bool accessible;

  /// El cajón está apartado u ocupado por el alumno actual.
  final bool mine;

  const ParkingSlot({
    required this.id,
    required this.floor,
    required this.wing,
    required this.number,
    required this.status,
    this.accessible = false,
    this.mine = false,
  });

  /// Código visible, por ejemplo "B-04".
  String get code => '$wing-${number.toString().padLeft(2, '0')}';
}

/// Lugares libres de un piso (resumen para Inicio).
class FloorSummary {
  final int floor;
  final int free;
  final int total;
  const FloorSummary({required this.floor, required this.free, required this.total});
}
