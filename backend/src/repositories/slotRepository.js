const { pool } = require('../db');

// Cajones con su estado calculado (vista slot_status).
const code = (r) => `${r.wing}-${String(r.number).padStart(2, '0')}`;

const toSlot = (r, userId) => ({
  id: r.id,
  floor: r.floor,
  wing: r.wing,
  number: r.number,
  code: code(r),
  kind: r.kind,
  accessible: r.kind === 'accessible',
  status: r.status,
  mine: r.holder_id != null && r.holder_id === userId,
});

async function listByFloor(floor, userId) {
  const { rows } = await pool.query(
    'SELECT * FROM slot_status WHERE floor = $1 ORDER BY wing, number',
    [floor],
  );
  return rows.map((r) => toSlot(r, userId));
}

async function summary() {
  const { rows } = await pool.query(
    `SELECT floor, count(*)::int AS total,
            count(*) FILTER (WHERE status = 'free')::int AS free
     FROM slot_status GROUP BY floor ORDER BY floor`,
  );
  return rows;
}

// Bloquea la fila del cajón dentro de una transacción (evita carreras entre alumnos).
async function lockById(id, db) {
  const { rows } = await db.query('SELECT * FROM slots WHERE id = $1 FOR UPDATE', [id]);
  return rows[0] ? { ...rows[0], code: code(rows[0]) } : null;
}

module.exports = { listByFloor, summary, lockById, code };
