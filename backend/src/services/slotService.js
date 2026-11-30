const { z } = require('zod');
const slots = require('../repositories/slotRepository');
const reservations = require('../repositories/reservationRepository');

const floorSchema = z.object({ floor: z.coerce.number().int().min(1).max(10) });

// Antes de responder se vencen las reservas pasadas, así el estado siempre está al día.
async function byFloor(userId, query) {
  const { floor } = floorSchema.parse(query);
  await reservations.expireStale();
  return slots.listByFloor(floor, userId);
}

async function summary() {
  await reservations.expireStale();
  return slots.summary();
}

module.exports = { byFloor, summary };
