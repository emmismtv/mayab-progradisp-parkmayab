enum SlotStatus { free, occupied, reserved }

/// Tipo de cajón (RN-12): los exclusivos ya están establecidos en el edificio.
/// accessible = movilidad reducida (azul); electric = vehículo eléctrico (verde).
enum SlotKind { regular, accessible, electric }

/// Cajón de estacionamiento del edificio (su estado lo calcula el servidor).
class ParkingSlot {
  final int id;
  final int floor;
  final String wing;
  final int number;
  final SlotStatus status;

  final SlotKind kind;

  /// El cajón está apartado u ocupado por el alumno actual.
  final bool mine;

  const ParkingSlot({
    required this.id,
    required this.floor,
    required this.wing,
    required this.number,
    required this.status,
    this.kind = SlotKind.regular,
    this.mine = false,
  });

  bool get accessible => kind == SlotKind.accessible;
  bool get electric => kind == SlotKind.electric;
  bool get exclusive => kind != SlotKind.regular;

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
