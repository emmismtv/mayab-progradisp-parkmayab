const { pool } = require('../db');

// Acceso a la tabla vehicles (siempre filtrado por el alumno dueño).
const toVehicle = (r) => r && {
  id: r.id,
  plate: r.plate,
  brand: r.brand,
  model: r.model,
  color: r.color,
  year: r.year,
  isElectric: r.is_electric,
  insuranceExpires: r.insurance_expires,
  createdAt: r.created_at,
};

async function listByUser(userId) {
  const { rows } = await pool.query('SELECT * FROM vehicles WHERE user_id = $1 ORDER BY created_at', [userId]);
  return rows.map(toVehicle);
}

async function findOwned(id, userId, db = pool) {
  const { rows } = await db.query('SELECT * FROM vehicles WHERE id = $1 AND user_id = $2', [id, userId]);
  return toVehicle(rows[0]);
}

async function create(userId, v) {
  const { rows } = await pool.query(
    `INSERT INTO vehicles (user_id, plate, brand, model, color, year, is_electric, insurance_expires)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING *`,
    [userId, v.plate, v.brand, v.model, v.color, v.year, v.isElectric, v.insuranceExpires],
  );
  return toVehicle(rows[0]);
}

async function update(id, userId, v) {
  const { rows } = await pool.query(
    `UPDATE vehicles SET plate = $3, brand = $4, model = $5, color = $6, year = $7,
            is_electric = $8, insurance_expires = $9
     WHERE id = $1 AND user_id = $2 RETURNING *`,
    [id, userId, v.plate, v.brand, v.model, v.color, v.year, v.isElectric, v.insuranceExpires],
  );
  return toVehicle(rows[0]);
}

async function remove(id, userId) {
  const { rowCount } = await pool.query('DELETE FROM vehicles WHERE id = $1 AND user_id = $2', [id, userId]);
  return rowCount > 0;
}

async function plateTaken(plate, exceptId = 0) {
  const { rows } = await pool.query('SELECT 1 FROM vehicles WHERE plate = $1 AND id <> $2', [plate, exceptId]);
  return rows.length > 0;
}

module.exports = { listByUser, findOwned, create, update, remove, plateTaken };
