/// Vehículo registrado por el alumno (RN-06: toda reserva usa uno).
class Vehicle {
  /// 0 mientras no se ha guardado en el servidor.
  final int id;
  final String plate;
  final String brand;
  final String model;
  final String color;
  final int year;
  final bool isElectric;
  final DateTime insuranceExpires;

  const Vehicle({
    this.id = 0,
    required this.plate,
    required this.brand,
    required this.model,
    required this.color,
    required this.year,
    required this.isElectric,
    required this.insuranceExpires,
  });

  String get label => '$brand $model · $plate';

  /// RN-11: con el seguro vencido no se puede apartar.
  bool get insuranceValid {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !insuranceExpires.isBefore(today);
  }
}
