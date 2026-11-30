import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../domain/entities/parking_slot.dart';
import '../../domain/entities/reservation.dart';
import '../widgets/common.dart';

/// Detalle de una visita: imagen (Hero), ubicación del cajón en grande
/// (piso, ala y cajón), datos de la visita y la nota del vehículo.
class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.reservation});
  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final r = reservation;
    final date = DateFormat('dd MMM yyyy', 'es');
    final time = DateFormat('HH:mm');
    final kindColor = switch (r.slotKind) {
      SlotKind.accessible => AppColors.accessible,
      SlotKind.electric => AppColors.electric,
      SlotKind.regular => AppColors.orange,
    };

    return Scaffold(
      appBar: brandAppBar(context, title: 'Detalle de visita', dark: true),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ReservationImage(
            reservation: r,
            width: double.infinity,
            height: 240,
            borderRadius: BorderRadius.zero,
          ),
          const SizedBox(height: 16),
          Pad(Row(children: [
            Expanded(child: Text('Tu lugar', style: AppText.slab(size: 22))),
            StatusLabel(r.status),
          ])),
          const SizedBox(height: 14),
          // Ubicación del cajón en grande.
          Pad(Row(children: [
            Expanded(child: _BigTile(label: 'PISO', value: '${r.floor}', color: kindColor)),
            const SizedBox(width: 10),
            Expanded(child: _BigTile(label: 'ALA', value: r.wing, color: kindColor)),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _BigTile(label: 'CAJÓN', value: r.slotCode, color: kindColor, filled: true),
            ),
          ])),
          if (r.slotKind != SlotKind.regular) ...[
            const SizedBox(height: 10),
            Pad(Row(children: [
              Icon(r.slotKind == SlotKind.accessible ? Icons.accessible : Icons.bolt,
                  color: kindColor),
              const SizedBox(width: 6),
              Text(
                r.slotKind == SlotKind.accessible
                    ? 'Cajón accesible (movilidad reducida)'
                    : 'Cajón para vehículos eléctricos',
                style: TextStyle(color: kindColor, fontWeight: FontWeight.w700),
              ),
            ])),
          ],
          const SectionTag('Visita'),
          Pad(Wrap(spacing: 8, runSpacing: 8, children: [
            InfoChip(Icons.calendar_today_outlined, date.format(r.createdAt)),
            InfoChip(Icons.schedule, 'Apartado ${time.format(r.createdAt)}'),
            if (r.checkedInAt != null)
              InfoChip(Icons.login, 'Entrada ${time.format(r.checkedInAt!)}'),
            if (r.checkedOutAt != null)
              InfoChip(Icons.logout, 'Salida ${time.format(r.checkedOutAt!)}'),
            InfoChip(Icons.directions_car_outlined, r.plate),
            InfoChip(Icons.hourglass_bottom, '${r.estimatedHours} h estimadas'),
          ])),
          const SectionTag('Nota del vehículo'),
          Pad(Text(r.note ?? 'Sin nota.',
              style: TextStyle(
                  fontSize: 16, color: r.note == null ? AppColors.grey : AppColors.ink))),
        ],
      ),
    );
  }
}

class _BigTile extends StatelessWidget {
  const _BigTile({
    required this.label,
    required this.value,
    required this.color,
    this.filled = false,
  });
  final String label;
  final String value;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : AppColors.ink;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: filled ? color : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(children: [
        Text(label,
            style: TextStyle(
                color: filled ? Colors.white70 : AppColors.grey,
                letterSpacing: 2,
                fontWeight: FontWeight.w700,
                fontSize: 12)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              style: AppText.slab(size: 44, color: fg, weight: FontWeight.w800)),
        ),
      ]),
    );
  }
}
