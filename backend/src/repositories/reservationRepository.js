const { pool } = require('../db');

// Acceso a reservations y gate_events.
const SELECT = `
  SELECT r.*, s.floor, s.wing, s.number, s.kind AS slot_kind
  FROM reservations r JOIN slots s ON s.id = r.slot_id`;

const toReservation = (r) => r && {
  id: r.id,
  slotId: r.slot_id,
  slotCode: `${r.wing}-${String(r.number).padStart(2, '0')}`,
  floor: r.floor,
  wing: r.wing,
  slotKind: r.slot_kind,
  accessible: r.slot_kind === 'accessible',
  vehicleId: r.vehicle_id,
  plate: r.plate,
  status: r.status,
  estimatedHours: r.estimated_hours,
  needsAccessible: r.needs_accessible,
  note: r.note,
  lat: r.lat,
  lng: r.lng,
  distanceM: r.distance_m,
  createdAt: r.created_at,
  expiresAt: r.expires_at,
  checkedInAt: r.checked_in_at,
  checkedOutAt: r.checked_out_at,
};

// RN-04: las reservas activas vencidas pasan a "expired" (libera el cajón).
async function expireStale(db = pool) {
  await db.query(`UPDATE reservations SET status = 'expired' WHERE status = 'active' AND expires_at < now()`);
}

async function findCurrent(userId, db = pool) {
  const { rows } = await db.query(`${SELECT} WHERE r.user_id = $1 AND r.status IN ('active', 'used')`, [userId]);
  return toReservation(rows[0]);
}

async function findOwned(id, userId, db = pool) {
  const { rows } = await db.query(`${SELECT} WHERE r.id = $1 AND r.user_id = $2`, [id, userId]);
  return toReservation(rows[0]);
}

async function slotIsTaken(slotId, db) {
  const { rows } = await db.query(
    `SELECT 1 FROM reservations WHERE slot_id = $1 AND status IN ('active', 'used')`,
    [slotId],
  );
  return rows.length > 0;
}

async function create(data, db) {
  const { rows } = await db.query(
    `INSERT INTO reservations (user_id, vehicle_id, plate, slot_id, estimated_hours, needs_accessible,
                               note, lat, lng, distance_m, expires_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, now() + make_interval(mins => $11))
     RETURNING id`,
    [data.userId, data.vehicleId, data.plate, data.slotId, data.estimatedHours, data.needsAccessible,
      data.note, data.lat, data.lng, data.distanceM, data.minutes],
  );
  return findOwned(rows[0].id, data.userId, db);
}

async function setStatus(id, status, db, extra = '') {
  await db.query(`UPDATE reservations SET status = $2 ${extra} WHERE id = $1`, [id, status]);
}

async function addGateEvent(reservationId, userId, type, gate, db) {
  await db.query(
    'INSERT INTO gate_events (reservation_id, user_id, type, gate) VALUES ($1, $2, $3, $4)',
    [reservationId, userId, type, gate],
  );
}

// Historial del alumno, opcionalmente filtrado por rango de fechas (YYYY-MM-DD).
async function listByUser(userId, { from, to } = {}) {
  const params = [userId];
  let where = 'r.user_id = $1';
  if (from) { params.push(from); where += ` AND r.created_at >= $${params.length}::date`; }
  if (to) { params.push(to); where += ` AND r.created_at < $${params.length}::date + 1`; }
  const { rows } = await pool.query(`${SELECT} WHERE ${where} ORDER BY r.created_at DESC LIMIT 200`, params);
  return rows.map(toReservation);
}

module.exports = { expireStale, findCurrent, findOwned, slotIsTaken, create, setStatus, addGateEvent, listByUser };
