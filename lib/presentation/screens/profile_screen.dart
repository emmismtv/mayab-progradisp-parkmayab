import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../domain/repositories/services.dart';
import '../controllers/auth_controller.dart';
import '../controllers/parking_controller.dart';
import '../controllers/shell_controller.dart';
import '../routes.dart';
import '../widgets/common.dart';

/// Perfil del alumno: foto (cámara/galería), tarjeta con datos de la cuenta
/// y accesos a vehículos, bitácora, ajustes y cierre de sesión.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _changePhoto(BuildContext context) async {
    final source = await showCupertinoModalPopup<PhotoSource>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Foto de perfil'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, PhotoSource.camera),
            child: const Text('Tomar foto'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, PhotoSource.gallery),
            child: const Text('Elegir de la galería'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    final auth = context.read<AuthController>();
    try {
      final file = await context.read<MediaService>().pickPhoto(source);
      if (file != null) await auth.setPhoto(file);
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final vehicles = context.watch<ParkingController>().vehicles;

    return Scaffold(
      appBar: brandAppBar(context, title: 'Perfil', dark: true),
      drawer: const AppDrawer(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
        children: [
          Center(
            child: Stack(children: [
              Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 20)],
                ),
                child: const ProfileAvatar(radius: 64, bordered: true),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Material(
                  color: AppColors.orange,
                  shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _changePhoto(context),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.photo_camera, color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppColors.orangeGradient,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                    color: AppColors.orange.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 8)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user?.name ?? '',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w500)),
                const SizedBox(height: 28),
                Text('ID: ${user?.studentId ?? ''}',
                    style: const TextStyle(color: Colors.white, fontSize: 13)),
                Text(user?.email ?? '', style: const TextStyle(color: Colors.white, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _MenuTile(
            icon: Icons.directions_car_outlined,
            label: 'Mis vehículos',
            trailing: '${vehicles.length}',
            onTap: () => context.read<ShellController>().go(Tabs.vehicles),
          ),
          _MenuTile(
            icon: Icons.receipt_long_outlined,
            label: 'Bitácora',
            onTap: () => Navigator.pushNamed(context, AppRoutes.activityLog),
          ),
          _MenuTile(
            icon: Icons.settings_outlined,
            label: 'Ajustes',
            onTap: () => Navigator.pushNamed(context, AppRoutes.settings),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            style: TextButton.styleFrom(
                foregroundColor: AppColors.occupied, minimumSize: const Size.fromHeight(48)),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: '¿Cerrar sesión?',
                  message: 'Tendrás que volver a entrar con tu correo y contraseña.',
                  confirmLabel: 'Cerrar sesión',
                  destructive: true);
              if (ok && context.mounted) await signOut(context);
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text('Versión 2.0.0', style: TextStyle(color: AppColors.grey, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.label, required this.onTap, this.trailing});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: AppColors.orange),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (trailing != null)
            Text(trailing!, style: const TextStyle(color: AppColors.grey)),
          const Icon(Icons.chevron_right, color: AppColors.grey),
        ]),
        onTap: onTap,
      ),
      const Divider(),
    ]);
  }
}
