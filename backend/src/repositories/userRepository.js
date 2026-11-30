const { pool } = require('../db');

// Acceso a la tabla users. Nunca devuelve password_hash fuera de findByEmail.
const PUBLIC = 'id, name, student_id, email, role, created_at';

const toUser = (r) => r && {
  id: r.id, name: r.name, studentId: r.student_id, email: r.email, role: r.role, createdAt: r.created_at,
};

async function create({ name, studentId, email, passwordHash }) {
  const { rows } = await pool.query(
    `INSERT INTO users (name, student_id, email, password_hash)
     VALUES ($1, $2, lower($3), $4) RETURNING ${PUBLIC}`,
    [name, studentId, email, passwordHash],
  );
  return toUser(rows[0]);
}

async function findByEmail(email) {
  const { rows } = await pool.query('SELECT * FROM users WHERE email = lower($1)', [email]);
  return rows[0] ? { ...toUser(rows[0]), passwordHash: rows[0].password_hash } : null;
}

async function findById(id) {
  const { rows } = await pool.query(`SELECT ${PUBLIC} FROM users WHERE id = $1`, [id]);
  return toUser(rows[0]);
}

async function existsByEmailOrStudentId(email, studentId) {
  const { rows } = await pool.query(
    'SELECT email = lower($1) AS email_taken FROM users WHERE email = lower($1) OR student_id = $2 LIMIT 1',
    [email, studentId],
  );
  return rows[0] || null;
}

module.exports = { create, findByEmail, findById, existsByEmailOrStudentId };
