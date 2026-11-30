const { pool } = require('../db');

// Acceso a la tabla permits. La imagen del comprobante (bytea) solo se lee
// en evidence(); los listados no la incluyen.
const COLUMNS = `
  p.id, p.user_id, p.type, p.vehicle_id, p.status, p.note, p.review_note,
  p.created_at, p.reviewed_at, u.name AS student_name, u.student_id, u.email,
  v.plate, v.brand, v.model, rv.name AS reviewer_name`;

const FROM = `
  FROM permits p
  JOIN users u ON u.id = p.user_id
  LEFT JOIN vehicles v ON v.id = p.vehicle_id
  LEFT JOIN users rv ON rv.id = p.reviewer_id`;

const toPermit = (r) => r && {
  id: r.id,
  type: r.type,
  status: r.status,
  vehicleId: r.vehicle_id,
  vehicle: r.plate ? { plate: r.plate, brand: r.brand, model: r.model } : null,
  note: r.note,
  reviewNote: r.review_note,
  reviewerName: r.reviewer_name,
  student: { id: r.user_id, name: r.student_name, studentId: r.student_id, email: r.email },
  evidenceUrl: `/api/permits/${r.id}/evidence`,
  createdAt: r.created_at,
  reviewedAt: r.reviewed_at,
};

async function create({ userId, type, vehicleId, note, evidence, mime }) {
  const { rows } = await pool.query(
    `INSERT INTO permits (user_id, type, vehicle_id, note, evidence, evidence_mime)
     VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
    [userId, type, vehicleId, note, evidence, mime],
  );
  return findById(rows[0].id);
}

async function findById(id) {
  const { rows } = await pool.query(`SELECT ${COLUMNS} ${FROM} WHERE p.id = $1`, [id]);
  return toPermit(rows[0]);
}

async function listByUser(userId) {
  const { rows } = await pool.query(`SELECT ${COLUMNS} ${FROM} WHERE p.user_id = $1 ORDER BY p.created_at DESC`, [userId]);
  return rows.map(toPermit);
}

async function listByStatus(status) {
  const { rows } = await pool.query(
    `SELECT ${COLUMNS} ${FROM} ${status ? 'WHERE p.status = $1' : ''} ORDER BY p.created_at ${status === 'pending' ? 'ASC' : 'DESC'} LIMIT 200`,
    status ? [status] : [],
  );
  return rows.map(toPermit);
}

async function openFor(userId, type, vehicleId) {
  const { rows } = await pool.query(
    `SELECT id, status FROM permits
     WHERE user_id = $1 AND type = $2 AND COALESCE(vehicle_id, 0) = COALESCE($3::int, 0)
       AND status IN ('pending', 'approved')`,
    [userId, type, vehicleId ?? null],
  );
  return rows[0] || null;
}

// ¿El alumno tiene permiso aprobado? (para electric, del vehículo indicado)
async function isApproved(userId, type, vehicleId = null, db = pool) {
  const { rows } = await db.query(
    `SELECT 1 FROM permits
     WHERE user_id = $1 AND type = $2 AND status = 'approved'
       AND COALESCE(vehicle_id, 0) = COALESCE($3::int, 0)`,
    [userId, type, vehicleId],
  );
  return rows.length > 0;
}

async function evidence(id) {
  const { rows } = await pool.query('SELECT user_id, evidence, evidence_mime FROM permits WHERE id = $1', [id]);
  return rows[0] || null;
}

async function review(id, reviewerId, status, reviewNote) {
  const { rowCount } = await pool.query(
    `UPDATE permits SET status = $3, reviewer_id = $2, review_note = $4, reviewed_at = now()
     WHERE id = $1 AND status = 'pending'`,
    [id, reviewerId, status, reviewNote],
  );
  return rowCount > 0;
}

module.exports = { create, findById, listByUser, listByStatus, openFor, isApproved, evidence, review };
