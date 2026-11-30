const { z } = require('zod');
const vehicles = require('../repositories/vehicleRepository');
const reservations = require('../repositories/reservationRepository');
const { conflict, notFound } = require('../errors');

const maxYear = () => new Date().getFullYear() + 1;

// Formulario de vehículo: texto, número, lógico y fecha.
const vehicleSchema = z.object({
  plate: z.string().trim().toUpperCase().regex(/^[A-Z0-9-]{5,12}$/, 'placas inválidas'),
  brand: z.string().trim().min(2).max(40),
  model: z.string().trim().min(1).max(40),
  color: z.string().trim().min(3).max(30),
  year: z.coerce.number().int().min(1980, 'año inválido').refine((y) => y <= maxYear(), 'año inválido'),
  isElectric: z.boolean().default(false),
  insuranceExpires: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'usa el formato AAAA-MM-DD'),
});

const list = (userId) => vehicles.listByUser(userId);

async function create(userId, body) {
  const data = vehicleSchema.parse(body);
  if (await vehicles.plateTaken(data.plate)) throw conflict('PLATE_TAKEN', 'Esas placas ya están registradas.');
  return vehicles.create(userId, data);
}

async function update(userId, id, body) {
  const data = vehicleSchema.parse(body);
  if (await vehicles.plateTaken(data.plate, id)) throw conflict('PLATE_TAKEN', 'Esas placas ya están registradas.');
  const updated = await vehicles.update(id, userId, data);
  if (!updated) throw notFound('No encontramos ese vehículo.');
  return updated;
}

// RN-10: no se puede borrar el vehículo de la reserva en curso.
async function remove(userId, id) {
  const current = await reservations.findCurrent(userId);
  if (current && current.vehicleId === id) {
    throw conflict('VEHICLE_IN_USE', 'Ese vehículo está en tu reserva actual.');
  }
  if (!(await vehicles.remove(id, userId))) throw notFound('No encontramos ese vehículo.');
}

module.exports = { list, create, update, remove };
