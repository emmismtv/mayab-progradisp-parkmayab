/// Alumno con sesión iniciada. Los datos vienen del servidor; la foto de
/// perfil se guarda solo en el teléfono.
class UserProfile {
  final int id;
  final String name;
  final String studentId;
  final String email;

  /// 'student' o 'caa' (personal que autoriza permisos).
  final String role;

  /// Solo el nombre del archivo; ver [AppPaths].
  final String? photoFile;

  const UserProfile({
    required this.id,
    required this.name,
    required this.studentId,
    required this.email,
    this.role = 'student',
    this.photoFile,
  });

  bool get isCaa => role == 'caa';

  String get firstName => name.trim().split(' ').first;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  UserProfile copyWith({String? photoFile}) => UserProfile(
        id: id,
        name: name,
        studentId: studentId,
        email: email,
        role: role,
        photoFile: photoFile ?? this.photoFile,
      );
}

/// Datos del formulario de registro.
class RegisterRequest {
  final String name;
  final String studentId;
  final String email;
  final String password;

  const RegisterRequest({
    required this.name,
    required this.studentId,
    required this.email,
    required this.password,
  });
}
