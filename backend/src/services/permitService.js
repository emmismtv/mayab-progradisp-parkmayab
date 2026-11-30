const { z } = require('zod');
const permits = require('../repositories/permitRepository');
const vehicles = require('../repositories/vehicleRepository');
const users = require('../repositories/userRepository');
const { badRequest, conflict, forbidden, notFound, unprocessable } = require('../errors');

const MAX_BYTES = 3 * 1024 * 1024; // RN-16: comprobante de máximo 3 MB
const MIMES = ['image/jpeg', 'image/png'];

const submitSchema = z.object({
  type: z.enum(['accessible', 'electric'], { message: 'tipo inválido' }),
  vehicleId: z.coerce.number().int().positive().optional().nullable(),
  note: z.string().trim().max(300).optional().nullable(),
  evidence: z.string().min(100, 'adjunta la foto del comprobante'),
  evidenceMime: z.enum(MIMES, { message: 'la foto debe ser JPG o PNG' }).default('image/jpeg'),
});

const reviewSchema = z.object({ note: z.string().trim().max(300).optional().nullable() });

/** El alumno solicita un permiso con la foto de su comprobante (base64). */
async function submit(userId, body) {
  const data = submitSchema.parse(body);
  let vehicleId = null;

  if (data.type === 'electric') {
    if (!data.vehicleId) throw badRequest('VEHICLE_REQUIRED', 'Selecciona el vehículo eléctrico.');
    const vehicle = await vehicles.findOwned(data.vehicleId, userId);
    if (!vehicle) throw notFound('No encontramos ese vehículo.');
    if (!vehicle.isElectric) {
      throw unprocessable('NOT_ELECTRIC', `Marca el vehículo ${vehicle.plate} como eléctrico antes de solicitar el permiso.`);
    }
    vehicleId = vehicle.id;
  }

  // RN-14: una sola solicitud abierta por tipo (y vehículo).
  const open = await permits.openFor(userId, data.type, vehicleId);
  if (open) {
    throw conflict('PERMIT_EXISTS', open.status === 'approved'
      ? 'Ya tienes este permiso aprobado.'
      : 'Ya tienes una solicitud en revisión por CAA.');
  }

  const evidence = Buffer.from(data.evidence, 'base64');
  if (evidence.length > MAX_BYTES) throw unprocessable('TOO_LARGE', 'La foto pesa más de 3 MB.');

  return permits.create({ userId, type: data.type, vehicleId, note: data.note || null, evidence, mime: data.evidenceMime });
}

const mine = (userId) => permits.listByUser(userId);

/** Imagen del comprobante: solo la ve su dueño o CAA. */
async function evidence(userId, id) {
  const row = await permits.evidence(id);
  if (!row) throw notFound('No encontramos ese permiso.');
  if (row.user_id !== userId) {
    const user = await users.findById(userId);
    if (user?.role !== 'caa') throw forbidden('FORBIDDEN', 'No puedes ver este comprobante.');
  }
  return row;
}

// ---- CAA
const listForReview = (status) =>
  permits.listByStatus(['pending', 'approved', 'rejected'].includes(status) ? status : null);

/** RN-15: solo CAA aprueba o rechaza; el rechazo necesita motivo. */
async function review(reviewerId, id, approve, body) {
  const { note } = reviewSchema.parse(body || {});
  if (!approve && !note) throw badRequest('NOTE_REQUIRED', 'Escribe el motivo del rechazo.');
  const ok = await permits.review(id, reviewerId, approve ? 'approved' : 'rejected', note || null);
  if (!ok) throw conflict('ALREADY_REVIEWED', 'Esa solicitud ya fue revisada.');
  return permits.findById(id);
}

module.exports = { submit, mine, evidence, listForReview, review };
