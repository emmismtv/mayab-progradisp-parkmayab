import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../domain/entities/permit.dart';
import '../../domain/entities/vehicle.dart';
import '../controllers/parking_controller.dart';
import '../routes.dart';
import '../widgets/common.dart';
import 'permits_screen.dart';

final _dateFmt = DateFormat('dd MMM yyyy', 'es');

/// Lista de vehículos del alumno (cargada del servidor con FutureBuilder).
class VehiclesScreen extends StatelessWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ParkingController>();
    return Scaffold(
      appBar: brandAppBar(context, title: 'Mis vehículos'),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.pushNamed(context, AppRoutes.vehicleForm),
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
      ),
      body: FutureBuilder<List<Vehicle>>(
        future: c.vehiclesFuture,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.cloud_off,
              title: 'No se pudieron cargar',
              message: '${snap.error}',
              action: FilledButton(onPressed: c.loadVehicles, child: const Text('Reintentar')),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          final list = snap.data ?? const [];
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.directions_car_outlined,
              title: 'Registra tu vehículo',
              message: 'Para apartar un cajón necesitas al menos un vehículo con seguro vigente.',
              action: FilledButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.vehicleForm),
                child: const Text('Agregar vehículo'),
              ),
            );
          }
          return RefreshIndicator.adaptive(
            onRefresh: c.loadVehicles,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _VehicleCard(vehicle: list[i]),
            ),
          );
        },
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.vehicle});
  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final ok = v.insuranceValid;
    return SoftCard(
      onTap: () => Navigator.pushNamed(context, AppRoutes.vehicleForm, arguments: v),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.orange.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(v.isElectric ? Icons.electric_car : Icons.directions_car_filled,
              color: AppColors.orange, size: 30),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.plate, style: AppText.slab(size: 18)),
            Text('${v.brand} ${v.model} · ${v.color} · ${v.year}',
                style: const TextStyle(color: AppColors.grey)),
            const SizedBox(height: 6),
            Row(children: [
              Icon(ok ? Icons.verified_user_outlined : Icons.warning_amber_rounded,
                  size: 16, color: ok ? AppColors.free : AppColors.occupied),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  ok
                      ? 'Seguro vigente hasta ${_dateFmt.format(v.insuranceExpires)}'
                      : 'Seguro vencido el ${_dateFmt.format(v.insuranceExpires)}',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ok ? AppColors.free : AppColors.occupied),
                ),
              ),
            ]),
          ]),
        ),
        const Icon(Icons.chevron_right, color: AppColors.grey),
      ]),
    );
  }
}

/// Formulario de vehículo: texto (placas, marca, modelo), lista (color),
/// número (año), lógico (eléctrico) y fecha (vencimiento del seguro).
class VehicleFormScreen extends StatefulWidget {
  const VehicleFormScreen({super.key, this.vehicle});
  final Vehicle? vehicle;

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  static const _colors = ['Blanco', 'Negro', 'Gris', 'Plata', 'Rojo', 'Azul', 'Verde', 'Otro'];

  final _form = GlobalKey<FormState>();
  late final _plate = TextEditingController(text: widget.vehicle?.plate);
  late final _brand = TextEditingController(text: widget.vehicle?.brand);
  late final _model = TextEditingController(text: widget.vehicle?.model);
  late final _year = TextEditingController(text: widget.vehicle?.year.toString());
  late String _color = _colors.contains(widget.vehicle?.color) ? widget.vehicle!.color : 'Blanco';
  late bool _electric = widget.vehicle?.isElectric ?? false;
  late DateTime? _insurance = widget.vehicle?.insuranceExpires;
  bool _busy = false;

  bool get _editing => widget.vehicle != null;

  @override
  void dispose() {
    for (final c in [_plate, _brand, _model, _year]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _insurance ?? now.add(const Duration(days: 180)),
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
      helpText: 'Vencimiento del seguro',
      locale: const Locale('es'),
    );
    if (picked != null) setState(() => _insurance = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_insurance == null) {
      showSnack(context, 'Elige la fecha de vencimiento del seguro.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<ParkingController>().saveVehicle(Vehicle(
            id: widget.vehicle?.id ?? 0,
            plate: _plate.text.trim().toUpperCase(),
            brand: _brand.text.trim(),
            model: _model.text.trim(),
            color: _color,
            year: int.parse(_year.text),
            isElectric: _electric,
            insuranceExpires: _insurance!,
          ));
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, _editing ? 'Vehículo actualizado.' : 'Vehículo registrado.');
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(context,
        title: '¿Borrar vehículo?',
        message: 'Se borrará ${widget.vehicle!.plate} de tu cuenta.',
        confirmLabel: 'Borrar',
        destructive: true);
    if (!ok || !mounted) return;
    try {
      await context.read<ParkingController>().deleteVehicle(widget.vehicle!);
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxYear = DateTime.now().year + 1;
    return Scaffold(
      appBar: brandAppBar(context,
          title: _editing ? 'Editar vehículo' : 'Nuevo vehículo', dark: true),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            const SectionTag('Datos del vehículo', top: 16),
            Pad(TextFormField(
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
                LengthLimitingTextInputFormatter(12),
              ],
              decoration: const InputDecoration(
                  labelText: 'Placas', hintText: 'YUC-123-A', prefixIcon: Icon(Icons.pin_outlined)),
              validator: (v) => (v == null || v.trim().length < 5) ? 'Placas inválidas' : null,
            )),
            const SizedBox(height: 14),
            Pad(Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _brand,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Marca'),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _model,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Modelo'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                ),
              ),
            ])),
            const SizedBox(height: 14),
            Pad(Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _color,
                  decoration: const InputDecoration(labelText: 'Color'),
                  items: [for (final c in _colors) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() => _color = v ?? _color),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _year,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(labelText: 'Año'),
                  validator: (v) {
                    final y = int.tryParse(v ?? '');
                    if (y == null || y < 1980 || y > maxYear) return '1980–$maxYear';
                    return null;
                  },
                ),
              ),
            ])),
            const SizedBox(height: 6),
            Pad(SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              activeTrackColor: AppColors.orange,
              value: _electric,
              onChanged: (v) => setState(() => _electric = v),
              secondary: Icon(Icons.electric_car,
                  color: _electric ? AppColors.orange : AppColors.grey),
              title: const Text('Vehículo eléctrico'),
            )),
            if (_electric) Pad(_ElectricPermitCard(vehicle: widget.vehicle)),
            const SectionTag('Seguro'),
            Pad(SoftCard(
              onTap: _pickDate,
              child: Row(children: [
                const Icon(Icons.event, color: AppColors.orange),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Vence el', style: TextStyle(color: AppColors.grey)),
                    Text(
                      _insurance == null ? 'Elegir fecha' : _dateFmt.format(_insurance!),
                      style: AppText.slab(size: 18),
                    ),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: AppColors.grey),
              ]),
            )),
            const SizedBox(height: 8),
            const Pad(Text(
              'Con el seguro vencido no podrás apartar cajón.',
              style: TextStyle(color: AppColors.grey, fontSize: 13),
            )),
            const SizedBox(height: 28),
            Pad(FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(_editing ? 'Guardar cambios' : 'Registrar vehículo'),
            )),
            if (_editing) ...[
              const SizedBox(height: 8),
              Pad(TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: AppColors.occupied, minimumSize: const Size.fromHeight(48)),
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Borrar vehículo'),
              )),
            ],
          ],
        ),
      ),
    );
  }
}

/// Estado de la validación de CAA para usar cajones verdes con este vehículo.
class _ElectricPermitCard extends StatelessWidget {
  const _ElectricPermitCard({required this.vehicle});
  final Vehicle? vehicle;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ParkingController>();
    final saved = vehicle != null && vehicle!.isElectric;
    final permit = saved ? c.permitFor(PermitType.electric, vehicleId: vehicle!.id) : null;

    final (String text, Color color) = !saved
        ? ('Guarda el vehículo y luego solicita a CAA la validación para usar los cajones verdes.',
            AppColors.grey)
        : permit == null
            ? ('Sin validar: solicita a CAA el permiso para usar los cajones verdes.', AppColors.grey)
            : switch (permit.status) {
                PermitStatus.approved => ('Validado por CAA: puedes usar los cajones verdes.', AppColors.free),
                PermitStatus.pending => ('Validación en revisión por CAA.', AppColors.reserved),
                PermitStatus.rejected => ('CAA rechazó la validación: ${permit.reviewNote ?? ''}', AppColors.occupied),
              };
    final canRequest = saved && (permit == null || permit.status == PermitStatus.rejected);

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.electric.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.electric.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.bolt, color: AppColors.electric),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
        ]),
        if (canRequest) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.electric),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.permitForm,
                arguments: PermitFormArgs(PermitType.electric, vehicleId: vehicle!.id)),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Solicitar validación a CAA'),
          ),
        ],
      ]),
    );
  }
}
