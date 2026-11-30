import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_paths.dart';
import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../domain/entities/permit.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/services.dart';
import '../controllers/caa_controller.dart';
import '../controllers/parking_controller.dart';
import '../routes.dart';
import '../widgets/common.dart';

final _fmt = DateFormat('dd MMM yyyy · HH:mm', 'es');

(String, Color, IconData) permitStatusStyle(PermitStatus s) => switch (s) {
      PermitStatus.pending => ('En revisión', AppColors.reserved, Icons.hourglass_top),
      PermitStatus.approved => ('Aprobado', AppColors.free, Icons.verified),
      PermitStatus.rejected => ('Rechazado', AppColors.occupied, Icons.block),
    };

(Color, IconData) permitTypeStyle(PermitType t) => switch (t) {
      PermitType.accessible => (AppColors.accessible, Icons.accessible),
      PermitType.electric => (AppColors.electric, Icons.bolt),
    };

/// Argumentos para abrir el formulario ya con un tipo (y vehículo) elegido.
class PermitFormArgs {
  final PermitType type;
  final int? vehicleId;
  const PermitFormArgs(this.type, {this.vehicleId});
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final PermitStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = permitStatusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

// ------------------------------------------------------- Mis permisos (alumno)
class PermitsScreen extends StatelessWidget {
  const PermitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ParkingController>();
    return Scaffold(
      appBar: brandAppBar(context, title: 'Permisos CAA', dark: true),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.pushNamed(context, AppRoutes.permitForm),
        icon: const Icon(Icons.add),
        label: const Text('Solicitar'),
      ),
      body: FutureBuilder<List<Permit>>(
        future: c.permitsFuture,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.cloud_off,
              title: 'No se pudieron cargar',
              message: '${snap.error}',
              action: FilledButton(onPressed: c.loadPermits, child: const Text('Reintentar')),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          final items = snap.data ?? const [];
          return RefreshIndicator.adaptive(
            onRefresh: c.loadPermits,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                const SectionTag('Cajones exclusivos', top: 16),
                const Pad(_ExclusiveInfo()),
                const SectionTag('Mis solicitudes'),
                if (items.isEmpty)
                  const Pad(Text(
                      'Aún no has solicitado permisos. Si tienes movilidad reducida o un vehículo eléctrico, solicítalo para usar los cajones exclusivos.',
                      style: TextStyle(color: AppColors.grey)))
                else
                  for (final p in items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: _MyPermitCard(permit: p),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ExclusiveInfo extends StatelessWidget {
  const _ExclusiveInfo();

  @override
  Widget build(BuildContext context) {
    Widget row(Color color, IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(text, style: const TextStyle(color: AppColors.grey, fontSize: 13)),
              ]),
            ),
          ]),
        );
    return SoftCard(
      child: Column(children: [
        row(AppColors.accessible, Icons.accessible, 'Cajones azules',
            'Movilidad reducida. Sube tu credencial o constancia médica.'),
        row(AppColors.electric, Icons.bolt, 'Cajones verdes',
            'Vehículos eléctricos. Sube la tarjeta de circulación del vehículo.'),
        const SizedBox(height: 4),
        const Text('El personal de CAA revisa cada solicitud y la aprueba o rechaza.',
            style: TextStyle(color: AppColors.grey, fontSize: 13)),
      ]),
    );
  }
}

class _MyPermitCard extends StatelessWidget {
  const _MyPermitCard({required this.permit});
  final Permit permit;

  @override
  Widget build(BuildContext context) {
    final p = permit;
    final (color, icon) = permitTypeStyle(p.type);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(p.typeLabel, style: AppText.slab(size: 17))),
          _StatusPill(p.status),
        ]),
        if (p.vehicleLabel != null) ...[
          const SizedBox(height: 6),
          Text(p.vehicleLabel!, style: const TextStyle(color: AppColors.grey)),
        ],
        const SizedBox(height: 6),
        Text('Enviada el ${_fmt.format(p.createdAt)}',
            style: const TextStyle(color: AppColors.grey, fontSize: 13)),
        if (p.reviewNote != null && p.reviewNote!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AppColors.surface, borderRadius: BorderRadius.circular(10)),
            child: Text('CAA: ${p.reviewNote}'),
          ),
        ],
        if (p.status == PermitStatus.rejected) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.permitForm,
                arguments: PermitFormArgs(p.type, vehicleId: p.vehicleId)),
            icon: const Icon(Icons.refresh),
            label: const Text('Enviar de nuevo'),
          ),
        ],
      ]),
    );
  }
}

// ----------------------------------------------------- Formulario de solicitud
class PermitFormScreen extends StatefulWidget {
  const PermitFormScreen({super.key, this.args});
  final PermitFormArgs? args;

  @override
  State<PermitFormScreen> createState() => _PermitFormScreenState();
}

class _PermitFormScreenState extends State<PermitFormScreen> {
  late PermitType _type = widget.args?.type ?? PermitType.accessible;
  late int? _vehicleId = widget.args?.vehicleId;
  final _note = TextEditingController();
  String? _photo;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(PhotoSource source) async {
    try {
      final file = await context.read<MediaService>().pickPhoto(source);
      if (file != null) setState(() => _photo = file);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _submit() async {
    final c = context.read<ParkingController>();
    final vehicle = c.vehicles.where((v) => v.id == _vehicleId).firstOrNull;
    setState(() => _busy = true);
    try {
      await c.requestPermit(
        type: _type,
        photoFile: _photo,
        vehicle: _type == PermitType.electric ? vehicle : null,
        note: _note.text,
      );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, 'Solicitud enviada. CAA la revisará pronto.');
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final electricVehicles =
        context.watch<ParkingController>().vehicles.where((v) => v.isElectric).toList();
    if (_type == PermitType.electric &&
        !electricVehicles.any((v) => v.id == _vehicleId)) {
      _vehicleId = electricVehicles.firstOrNull?.id;
    }

    return Scaffold(
      appBar: brandAppBar(context, title: 'Solicitar permiso', dark: true),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SectionTag('Tipo de permiso', top: 16),
          Pad(SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<PermitType>(
              groupValue: _type,
              thumbColor: AppColors.orange,
              backgroundColor: AppColors.surface,
              onValueChanged: (v) => setState(() => _type = v ?? _type),
              children: {
                for (final t in PermitType.values)
                  t: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      t == PermitType.accessible ? 'Movilidad reducida' : 'Vehículo eléctrico',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _type == t ? Colors.white : AppColors.ink),
                    ),
                  ),
              },
            ),
          )),
          const SizedBox(height: 12),
          Pad(Text(
            _type == PermitType.accessible
                ? 'Te permitirá usar los cajones azules. Adjunta tu credencial de discapacidad o una constancia médica.'
                : 'Te permitirá usar los cajones verdes con este vehículo. Adjunta su tarjeta de circulación.',
            style: const TextStyle(color: AppColors.grey),
          )),
          if (_type == PermitType.electric) ...[
            const SectionTag('Vehículo'),
            Pad(electricVehicles.isEmpty
                ? SoftCard(
                    onTap: () => Navigator.pushNamed(context, AppRoutes.vehicleForm),
                    child: const Row(children: [
                      Icon(Icons.electric_car, color: AppColors.electric),
                      SizedBox(width: 12),
                      Expanded(
                          child: Text('Registra un vehículo marcado como eléctrico para continuar')),
                      Icon(Icons.chevron_right, color: AppColors.grey),
                    ]),
                  )
                : DropdownButtonFormField<int>(
                    initialValue: _vehicleId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Vehículo eléctrico', prefixIcon: Icon(Icons.electric_car)),
                    items: [
                      for (final Vehicle v in electricVehicles)
                        DropdownMenuItem(value: v.id, child: Text(v.label)),
                    ],
                    onChanged: (v) => setState(() => _vehicleId = v),
                  )),
          ],
          const SectionTag('Comprobante'),
          Pad(ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: _photo == null
                ? Container(
                    height: 170,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: Border.all(color: AppColors.line, width: 1.5),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.document_scanner_outlined, size: 42, color: AppColors.grey),
                      SizedBox(height: 8),
                      Text('Foto del documento (obligatoria)',
                          style: TextStyle(color: AppColors.grey)),
                    ]),
                  )
                : Image.file(AppPaths.photo(_photo!),
                    height: 220, width: double.infinity, fit: BoxFit.cover),
          )),
          const SizedBox(height: 10),
          Pad(Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(PhotoSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Cámara'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(PhotoSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galería'),
              ),
            ),
          ])),
          const SectionTag('Comentario para CAA'),
          Pad(TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Opcional'),
          )),
          const SizedBox(height: 12),
          Pad(FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            label: const Text('Enviar a CAA'),
          )),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Panel CAA
class CaaPanelScreen extends StatefulWidget {
  const CaaPanelScreen({super.key});

  @override
  State<CaaPanelScreen> createState() => _CaaPanelScreenState();
}

class _CaaPanelScreenState extends State<CaaPanelScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<CaaController>().load());
  }

  @override
  Widget build(BuildContext context) {
    final caa = context.watch<CaaController>();
    const labels = {
      PermitStatus.pending: 'Pendientes',
      PermitStatus.approved: 'Aprobadas',
      PermitStatus.rejected: 'Rechazadas',
    };
    return Scaffold(
      appBar: brandAppBar(context, title: 'Panel CAA', dark: true),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<PermitStatus>(
              groupValue: caa.filter,
              thumbColor: AppColors.orange,
              backgroundColor: AppColors.surface,
              onValueChanged: (v) => caa.load(v),
              children: {
                for (final e in labels.entries)
                  e.key: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(e.value,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: caa.filter == e.key ? Colors.white : AppColors.ink)),
                  ),
              },
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Permit>>(
            future: caa.future,
            builder: (context, snap) {
              if (snap.hasError) {
                return EmptyState(
                    icon: Icons.error_outline, title: 'Algo salió mal', message: '${snap.error}');
              }
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator.adaptive());
              }
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                return const EmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Sin solicitudes',
                  message: 'No hay solicitudes en esta categoría.',
                );
              }
              return RefreshIndicator.adaptive(
                onRefresh: () async {
                  caa.load();
                  await caa.future;
                },
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, i) => _ReviewCard(permit: items[i]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.permit});
  final Permit permit;

  Future<void> _reject(BuildContext context) async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Motivo del rechazo'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Ej. La foto no es legible'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Volver')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Rechazar', style: TextStyle(color: AppColors.occupied)),
          ),
        ],
      ),
    );
    if (note == null || !context.mounted) return;
    if (note.isEmpty) {
      showSnack(context, 'Escribe el motivo del rechazo.', error: true);
      return;
    }
    try {
      await context.read<CaaController>().reject(permit, note);
      if (context.mounted) showSnack(context, 'Solicitud rechazada.');
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _approve(BuildContext context) async {
    final ok = await confirmDialog(context,
        title: '¿Aprobar permiso?',
        message: '${permit.studentName} podrá usar los cajones ${permit.type == PermitType.accessible ? 'azules' : 'verdes'}.',
        confirmLabel: 'Aprobar');
    if (!ok || !context.mounted) return;
    try {
      await context.read<CaaController>().approve(permit);
      HapticFeedback.mediumImpact();
      if (context.mounted) showSnack(context, 'Permiso aprobado.');
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  void _openEvidence(BuildContext context, Map<String, String> headers) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        child: InteractiveViewer(
          child: Image.network(permit.evidenceUrl, headers: headers, fit: BoxFit.contain),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = permit;
    final headers = context.read<CaaController>().evidenceHeaders;
    final (color, icon) = permitTypeStyle(p.type);
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          onTap: () => _openEvidence(context, headers),
          child: SizedBox(
            height: 170,
            child: Stack(fit: StackFit.expand, children: [
              Image.network(
                p.evidenceUrl,
                headers: headers,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.surface,
                  child: const Icon(Icons.broken_image_outlined, color: AppColors.grey),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration:
                      BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, color: Colors.white, size: 16),
                    const SizedBox(width: 4),
                    Text(p.typeLabel,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ]),
                ),
              ),
              const Positioned(
                right: 12,
                bottom: 12,
                child: Icon(Icons.zoom_in, color: Colors.white, shadows: [Shadow(blurRadius: 6)]),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(p.studentName, style: AppText.slab(size: 17))),
              _StatusPill(p.status),
            ]),
            Text('ID ${p.studentId} · ${p.studentEmail}',
                style: const TextStyle(color: AppColors.grey, fontSize: 13)),
            if (p.vehicleLabel != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.electric_car, size: 18, color: AppColors.electric),
                const SizedBox(width: 6),
                Expanded(child: Text(p.vehicleLabel!)),
              ]),
            ],
            if (p.note != null && p.note!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“${p.note}”', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 6),
            Text('Enviada el ${_fmt.format(p.createdAt)}',
                style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            if (p.reviewNote != null && p.reviewNote!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Nota: ${p.reviewNote}', style: const TextStyle(fontSize: 13)),
              ),
            if (p.status == PermitStatus.pending) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.occupied),
                    onPressed: () => _reject(context),
                    icon: const Icon(Icons.close),
                    label: const Text('Rechazar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.free),
                    onPressed: () => _approve(context),
                    icon: const Icon(Icons.check),
                    label: const Text('Aprobar'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}
