/// Aviso del campus que se muestra en el carrusel de Inicio.
class Announcement {
  final int id;
  final String title;
  final String body;

  /// URL completa de la imagen (servida por la API), si tiene.
  final String? imageUrl;
  final String category;

  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl,
    this.category = 'info',
  });
}

/// Un registro de la bitácora local (archivo plano).
class ActivityEntry {
  final DateTime time;
  final String type;
  final String message;

  const ActivityEntry({required this.time, required this.type, required this.message});
}
