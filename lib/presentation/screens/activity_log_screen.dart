import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/repositories/repositories.dart';
import '../widgets/common.dart';

/// Muestra la bitácora guardada en el archivo plano del teléfono.
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  late final ActivityLog _log = context.read<ActivityLog>();
  late Future<List<ActivityEntry>> _future = _log.read();

  Future<void> _reload() async {
    setState(() => _future = _log.read());
    await _future;
  }

  Future<void> _clear() async {
    final ok = await confirmDialog(context,
        title: '¿Borrar bitácora?',
        message: 'Se eliminará el archivo con todos los registros.',
        confirmLabel: 'Borrar',
        destructive: true);
    if (!ok) return;
    try {
      await _log.clear();
      await _reload();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  IconData _icon(String type) => switch (type) {
        'reserva' => Icons.local_parking,
        'entrada' => Icons.login,
        'salida' => Icons.logout,
        'cancelación' => Icons.cancel_outlined,
        'vehículo' => Icons.directions_car_outlined,
        'sesión' => Icons.person_outline,
        _ => Icons.info_outline,
      };

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy · HH:mm', 'es');
    return Scaffold(
      appBar: brandAppBar(context, title: 'Bitácora', dark: true, actions: [
        IconButton(
            tooltip: 'Borrar', onPressed: _clear, icon: const Icon(Icons.delete_outline)),
      ]),
      body: FutureBuilder<List<ActivityEntry>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
                icon: Icons.error_outline, title: 'Algo salió mal', message: '${snap.error}');
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          final items = snap.data!;
          return RefreshIndicator.adaptive(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                const SectionTag('Archivo plano', top: 16),
                Pad(SoftCard(
                  child: Row(children: [
                    const Icon(Icons.description_outlined, color: AppColors.orange),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('bitacora.jsonl · ${items.length} registros',
                            style: AppText.slab(size: 16)),
                        const SizedBox(height: 4),
                        Text(_log.filePath,
                            style: const TextStyle(color: AppColors.grey, fontSize: 12)),
                      ]),
                    ),
                  ]),
                )),
                const SectionTag('Actividad'),
                if (items.isEmpty)
                  const Pad(Text('Aún no hay actividad registrada.',
                      style: TextStyle(color: AppColors.grey)))
                else
                  for (final e in items)
                    Pad(ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.orange.withValues(alpha: 0.12),
                        child: Icon(_icon(e.type), color: AppColors.orange),
                      ),
                      title: Text(e.message),
                      subtitle: Text('${e.type} · ${fmt.format(e.time)}'),
                    )),
              ],
            ),
          );
        },
      ),
    );
  }
}
