const fs = require('fs');
const path = require('path');
const { pool } = require('./db');

const sql = (file) => fs.readFileSync(path.join(__dirname, '..', 'db', file), 'utf8');

/**
 * Crea las tablas y los datos iniciales si la base está vacía.
 * Con `force` las vuelve a crear desde cero (borra todo).
 */
async function migrate({ force = false } = {}) {
  const { rows } = await pool.query("SELECT to_regclass('public.users') AS exists");
  if (rows[0].exists && !force) return false;
  await pool.query(sql('schema.sql'));
  await pool.query(sql('seed.sql'));
  return true;
}

module.exports = { migrate };

// Uso directo: node src/migrate.js [--force]
if (require.main === module) {
  migrate({ force: process.argv.includes('--force') })
    .then((ran) => console.log(ran ? 'Base de datos creada con datos iniciales.' : 'La base ya existía; no se cambió.'))
    .catch((err) => { console.error(err); process.exitCode = 1; })
    .finally(() => pool.end());
}
