const { z } = require('zod');
const config = require('../config');
const { transaction } = require('../db');
const { distanceMeters } = require('../geo');
const reservations = require('../repositories/reservationRepository');
const slots = require('../repositories/slotRepository');
const vehicles = require('../repositories/vehicleRepository');
const permits = require('../repositories/permitRepository');
const { badRequest, conflict, forbidden, gone, notFound, unprocessable } = require('../errors');

const createSchema = z.object({
  slotId: z.coerce.number().int().positive(),
  vehicleId: z.coerce.number().int().positive(),
  lat: z.coerce.number().min(-90).max(90),
  lng: z.coerce.number().min(-180).max(180),
  estimatedHours: z.coerce.number().int().min(1, 'mínimo 1 hora').max(12, 'máximo 12 horas').default(2),
  needsAccessible: z.boolean().default(false),
  note: z.string().trim().max(500).optional().nullable(),
  demo: z.boolean().default(false),
});

const rangeSchema = z.object({
  from: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  to: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
});

/** Aparta un cajón aplicando todas las reglas de negocio en una sola transacción. */
async function create(userId, body) {
  const data = createSchema.parse(body);
  const { lat, lng, radiusMeters } = config.campus;
  const distance = Math.round(distanceMeters(data.lat, data.lng, lat, lng));

  // RN-01: geocerca de 2 km (el modo demostración solo si el servidor lo permite).
  if (distance > radiusMeters && !(data.demo && config.allowDemo)) {
    throw forbidden('OUT_OF_RANGE', `Estás a ${(distance / 1000).toFixed(1)} km. Debes estar a menos de ${radiusMeters / 1000} km del campus.`);
  }

  return transaction(async (db) => {
    await reservations.expireStale(db);

    // RN-02: una sola reserva vigente por alumno.
    const current = await reservations.findCurrent(userId, db);
    if (current) throw conflict('HAS_RESERVATION', `Ya tienes el cajón ${current.slotCode} apartado.`);

    // RN-06: el vehículo debe ser del alumno. RN-11: con seguro vigente.
    const vehicle = await vehicles.findOwned(data.vehicleId, userId, db);
    if (!vehicle) throw notFound('Selecciona uno de tus vehículos registrados.');
    if (vehicle.insuranceExpires < new Date().toISOString().slice(0, 10)) {
      throw unprocessable('INSURANCE_EXPIRED', `El seguro del vehículo ${vehicle.plate} está vencido. Actualiza la fecha.`);
    }

    // Bloquea el cajón para que dos alumnos no lo aparten al mismo tiempo.
    const slot = await slots.lockById(data.slotId, db);
    if (!slot) throw notFound('Ese cajón no existe.');

    // RN-07: cajón accesible (azul) solo con permiso de movilidad reducida aprobado por CAA.
    if (slot.kind === 'accessible' && !(await permits.isApproved(userId, 'accessible', null, db))) {
      throw forbidden('PERMIT_REQUIRED', `El cajón ${slot.code} es para movilidad reducida. Solicita tu permiso a CAA en la app.`);
    }
    // RN-13: cajón eléctrico (verde) solo con vehículo eléctrico con permiso aprobado por CAA.
    if (slot.kind === 'electric') {
      if (!vehicle.isElectric) {
        throw unprocessable('ELECTRIC_ONLY', `El cajón ${slot.code} es solo para vehículos eléctricos.`);
      }
      if (!(await permits.isApproved(userId, 'electric', vehicle.id, db))) {
        throw forbidden('PERMIT_REQUIRED', `Tu vehículo ${vehicle.plate} aún no tiene el permiso de eléctrico aprobado por CAA.`);
      }
    }

    // RN-03: el cajón debe estar libre.
    if (await reservations.slotIsTaken(slot.id, db)) {
      throw conflict('SLOT_TAKEN', `El cajón ${slot.code} acaba de ser apartado por otro alumno.`);
    }

    return reservations.create({
      userId,
      vehicleId: vehicle.id,
      plate: vehicle.plate,
      slotId: slot.id,
      estimatedHours: data.estimatedHours,
      needsAccessible: slot.kind === 'accessible',
      note: data.note || null,
      lat: data.lat,
      lng: data.lng,
      distanceM: distance,
      minutes: config.reservationMinutes, // RN-04: 15 minutos para llegar
    }, db);
  });
}

async function current(userId) {
  await reservations.expireStale();
  return reservations.findCurrent(userId);
}

async function history(userId, query) {
  const range = rangeSchema.parse(query);
  if (range.from && range.to && range.from > range.to) {
    throw badRequest('BAD_RANGE', 'La fecha inicial debe ser anterior a la final.');
  }
  await reservations.expireStale();
  return reservations.listByUser(userId, range);
}

async function getOwned(userId, id, db) {
  const r = await reservations.findOwned(id, userId, db);
  if (!r) throw notFound('No encontramos esa reserva.');
  return r;
}

/** RN-05: la pluma abre solo con el QR correcto y una reserva vigente. */
async function checkIn(userId, id, body) {
  const { qr } = z.object({ qr: z.string().min(1) }).parse(body);
  if (qr.trim() !== config.gateQr) throw badRequest('INVALID_QR', 'Este QR no pertenece a la pluma de ParkMayab.');
  return transaction(async (db) => {
    await reservations.expireStale(db);
    const r = await getOwned(userId, Number(id), db);
    if (r.status === 'used') throw conflict('ALREADY_IN', 'Ya registraste tu entrada.');
    if (r.status === 'expired') throw gone('EXPIRED', 'Tu reserva expiró. Aparta otro lugar.');
    if (r.status !== 'active') throw conflict('NOT_ACTIVE', 'Esa reserva ya no está vigente.');
    await reservations.setStatus(r.id, 'used', db, ', checked_in_at = now()');
    await reservations.addGateEvent(r.id, userId, 'entry', config.gateQr.split('|')[1], db);
    return reservations.findOwned(r.id, userId, db);
  });
}

/** Salida del estacionamiento: libera el cajón. */
async function checkOut(userId, id) {
  return transaction(async (db) => {
    const r = await getOwned(userId, Number(id), db);
    if (r.status !== 'used') throw conflict('NOT_PARKED', 'Solo puedes salir si ya entraste.');
    await reservations.setStatus(r.id, 'completed', db, ', checked_out_at = now()');
    await reservations.addGateEvent(r.id, userId, 'exit', config.gateQr.split('|')[1], db);
    return reservations.findOwned(r.id, userId, db);
  });
}

/** Cancela una reserva que aún no se usa. */
async function cancel(userId, id) {
  return transaction(async (db) => {
    await reservations.expireStale(db);
    const r = await getOwned(userId, Number(id), db);
    if (r.status !== 'active') throw conflict('NOT_ACTIVE', 'Solo puedes cancelar una reserva apartada.');
    await reservations.setStatus(r.id, 'cancelled', db);
    return reservations.findOwned(r.id, userId, db);
  });
}

module.exports = { create, current, history, checkIn, checkOut, cancel };
