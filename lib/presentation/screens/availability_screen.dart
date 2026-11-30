import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/sync_status.dart';
import '../../core/theme.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/permit.dart';
import '../controllers/parking_controller.dart';
import '../controllers/shell_controller.dart';
import '../routes.dart';
import '../widgets/common.dart';
import 'permits_screen.dart';

/// Plano del piso: alas A y B a los lados del carril central.
/// Mientras está visible, se actualiza cada 5 segundos desde el servidor,
/// así se ven en vivo los cajones que apartan otros alumnos.
class AvailabilityScreen extends StatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  State<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends State<AvailabilityScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: AppConstants.livePollSeconds), (_) {
      if (!mounted) return;
      final shell = context.read<ShellController>();
      // Solo consulta si la sección Lugares está en pantalla.
      if (shell.index == Tabs.spots && ModalRoute.of(context)?.isCurrent == true) {
        context.read<ParkingController>().pollFloor(shell.floor);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ParkingController>();
    final shell = context.watch<ShellController>();
    final offline = context.watch<SyncStatus>().offline;

    return Scaffold(
      appBar: brandAppBar(context, title: 'Lugares'),
      drawer: const AppDrawer(),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: shell.floor,
                thumbColor: AppColors.orange,
                backgroundColor: AppColors.surface,
                onValueChanged: (v) {
                  if (v == null) return;
                  HapticFeedback.selectionClick();
                  shell.selectFloor(v);
                },
                children: {
                  for (var f = 1; f <= AppConstants.floors; f++)
                    f: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('Piso $f',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: shell.floor == f
                                  ? Colors.white
                                  : AppColors.ink)),
                    ),
                },
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _LegendDot(AppColors.free, 'Libre'),
                _LegendDot(AppColors.occupied, 'Ocupado'),
                _LegendDot(AppColors.reserved, 'Apartado'),
                _LegendDot(AppColors.accessible, 'Accesible', icon: Icons.accessible),
                _LegendDot(AppColors.electric, 'Eléctrico', icon: Icons.bolt),
              ],
            ),
          ),
          if (c.current != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.reserved.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline, color: AppColors.reserved),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      'Ya tienes el cajón ${c.current!.slotCode}. Termina esa visita para apartar otro.'),
                ),
              ]),
            ),
          Expanded(
            child: FutureBuilder<List<ParkingSlot>>(
              future: c.floorFuture(shell.floor),
              initialData: c.lastSlots(shell.floor),
              builder: (context, snap) {
                if (snap.hasError && !snap.hasData) {
                  return EmptyState(
                    icon: Icons.cloud_off,
                    title: 'Sin datos',
                    message: '${snap.error}',
                    action: FilledButton(
                      onPressed: () => c.pollFloor(shell.floor),
                      child: const Text('Reintentar'),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return const Center(
                      child: CircularProgressIndicator.adaptive());
                }
                return RefreshIndicator.adaptive(
                  onRefresh: () => c.pollFloor(shell.floor),
                  child: _FloorPlan(
                    slots: snap.data!,
                    enabled: c.current == null && c.canReserve,
                    canReserve: c.canReserve,
                    live: _LiveBadge(offline: offline, updatedAt: c.liveUpdatedAt),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot(this.color, this.label, {this.icon});
  final Color color;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          child: icon == null ? null : Icon(icon, size: 12, color: Colors.white),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 13)),
      ]);
}

class _FloorPlan extends StatelessWidget {
  const _FloorPlan({
    required this.slots,
    required this.enabled,
    required this.canReserve,
    required this.live,
  });
  final List<ParkingSlot> slots;
  final bool enabled;
  final bool canReserve;
  final Widget live;

  @override
  Widget build(BuildContext context) {
    final free = slots.where((s) => s.status == SlotStatus.free).length;
    final wings = AppConstants.wings;

    Widget wing(String w) => Column(children: [
          Text('Ala $w', style: AppText.slab(size: 15)),
          const SizedBox(height: 8),
          for (final s in slots.where((s) => s.wing == w))
            _SlotTile(slot: s, enabled: enabled),
        ]);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(children: [
          Text('$free', style: AppText.slab(size: 26, color: AppColors.free)),
          const SizedBox(width: 6),
          Text('de ${slots.length} libres',
              style: const TextStyle(color: AppColors.grey, fontSize: 15)),
          const Spacer(),
          live,
        ]),
        if (!canReserve)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Acércate a menos de 2 km del campus para apartar.',
                style: TextStyle(color: AppColors.occupied)),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: wing(wings.first)),
              const _Lane(),
              Expanded(child: wing(wings.last)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.login, color: AppColors.grey, size: 18),
          SizedBox(width: 6),
          Text('Entrada y rampa', style: TextStyle(color: AppColors.grey)),
        ]),
      ],
    );
  }
}

/// Carril central con flechas de circulación.
class _Lane extends StatelessWidget {
  const _Lane();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      child: Column(children: [
        const SizedBox(height: 30),
        for (var i = 0; i < 10; i++)
          SizedBox(
            height: 58,
            child: Center(
              child: i.isEven
                  ? Container(width: 3, height: 26, color: AppColors.tan)
                  : const Icon(Icons.keyboard_double_arrow_up,
                      color: AppColors.tan),
            ),
          ),
      ]),
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({required this.slot, required this.enabled});
  final ParkingSlot slot;
  final bool enabled;

  /// Cajón exclusivo sin permiso: explica qué falta y lleva a solicitarlo.
  void _explainExclusive(BuildContext context) {
    final c = context.read<ParkingController>();
    final type = slot.accessible ? PermitType.accessible : PermitType.electric;
    final pending = c.permits.any((p) => p.type == type && p.status == PermitStatus.pending);
    final color = slot.accessible ? AppColors.accessible : AppColors.electric;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: color,
              child: Icon(slot.accessible ? Icons.accessible : Icons.bolt,
                  color: Colors.white, size: 34),
            ),
            const SizedBox(height: 12),
            Text('Cajón ${slot.code} exclusivo', style: AppText.slab(size: 20)),
            const SizedBox(height: 8),
            Text(
              pending
                  ? 'Tu solicitud está en revisión por CAA. Te avisaremos aquí en cuanto la aprueben.'
                  : slot.accessible
                      ? 'Este cajón es para personas con movilidad reducida. Necesitas un permiso aprobado por CAA.'
                      : 'Este cajón es para vehículos eléctricos con permiso aprobado por CAA.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.grey),
            ),
            const SizedBox(height: 20),
            if (!pending)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, AppRoutes.permitForm,
                      arguments: PermitFormArgs(type));
                },
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Solicitar permiso'),
              )
            else
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, AppRoutes.permits);
                },
                child: const Text('Ver mis solicitudes'),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Los exclusivos ya establecidos: azul (accesible) y verde (eléctrico).
    final Color? kindColor = slot.accessible
        ? AppColors.accessible
        : slot.electric
            ? AppColors.electric
            : null;
    final kindIcon = slot.accessible ? Icons.accessible : (slot.electric ? Icons.bolt : null);

    final (Color color, Color bg, IconData? icon) = switch (slot.status) {
      SlotStatus.free => (
          kindColor ?? AppColors.free,
          kindColor?.withValues(alpha: 0.16) ?? Colors.white,
          kindIcon
        ),
      SlotStatus.occupied => (
          AppColors.occupied,
          AppColors.occupied.withValues(alpha: 0.12),
          Icons.directions_car_filled
        ),
      SlotStatus.reserved => (
          AppColors.reserved,
          AppColors.reserved.withValues(alpha: 0.15),
          Icons.bookmark
        ),
    };
    final tappable = enabled && slot.status == SlotStatus.free;
    final shownIcon = slot.mine ? Icons.star_rounded : icon;

    return Container(
      height: 50,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: slot.mine ? AppColors.orange : color, width: slot.mine ? 3 : 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: tappable
              ? () {
                  HapticFeedback.lightImpact();
                  if (slot.exclusive && !context.read<ParkingController>().canUse(slot)) {
                    _explainExclusive(context);
                    return;
                  }
                  Navigator.pushNamed(context, AppRoutes.reserve, arguments: slot);
                }
              : null,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (shownIcon != null) ...[
                Icon(shownIcon, color: slot.mine ? AppColors.orange : color, size: 18),
                const SizedBox(width: 6),
              ],
              Text(slot.code,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Indicador "En vivo" con la hora de la última actualización.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.offline, required this.updatedAt});
  final bool offline;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final color = offline ? AppColors.occupied : AppColors.free;
    final time = updatedAt == null
        ? ''
        : ' · ${updatedAt!.hour.toString().padLeft(2, '0')}:${updatedAt!.minute.toString().padLeft(2, '0')}:${updatedAt!.second.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(offline ? Icons.cloud_off : Icons.circle, size: offline ? 14 : 9, color: color),
        const SizedBox(width: 6),
        Text(offline ? 'Sin conexión' : 'En vivo$time',
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}
