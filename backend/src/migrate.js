const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const config = require('./config');
const { pool } = require('./db');

const sql = (file) => fs.readFileSync(path.join(__dirname, '..', 'db', file), 'utf8');

// Migraciones para bases creadas con versiones anteriores del esquema.
const MIGRATIONS = [
  { version: 2, file: 'migrations/002_permisos_y_cajones_exclusivos.sql' },
];

/**
 * Prepara la base de datos:
 *  - vacía (o con `force`): crea todo con schema.sql + seed.sql;
 *  - existente: aplica las migraciones pendientes.
 * Devuelve una descripción de lo que hizo.
 */
async function migrate({ force = false } = {}) {
  const { rows } = await pool.query("SELECT to_regclass('public.users') AS exists");
  if (!rows[0].exists || force) {
    await pool.query(sql('schema.sql'));
    await pool.query(sql('seed.sql'));
    return 'Base de datos creada con datos iniciales.';
  }

  await pool.query('CREATE TABLE IF NOT EXISTS schema_version (version INTEGER NOT NULL)');
  const { rows: v } = await pool.query('SELECT COALESCE(max(version), 1) AS version FROM schema_version');
  let current = v[0].version;
  const applied = [];
  for (const m of MIGRATIONS.filter((x) => x.version > current)) {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      await client.query(sql(m.file));
      await client.query('INSERT INTO schema_version (version) VALUES ($1)', [m.version]);
      await client.query('COMMIT');
      current = m.version;
      applied.push(m.version);
    } catch (err) {
      await client.query('ROLLBACK');
      throw err;
    } finally {
      client.release();
    }
  }
  return applied.length ? `Migraciones aplicadas: ${applied.join(', ')}.` : null;
}

/**
 * Crea (o actualiza) la cuenta del personal de CAA con las variables de
 * entorno CAA_EMAIL y CAA_PASSWORD. Así la contraseña nunca está en el código.
 */
async function ensureCaaAccount({ email, password, name } = config.caa) {
  if (!email || !password) return false;
  const hash = await bcrypt.hash(password, 10);
  await pool.query(
    `INSERT INTO users (name, student_id, email, password_hash, role)
     VALUES ($1, 'CAA0001', lower($2), $3, 'caa')
     ON CONFLICT (email) DO UPDATE SET password_hash = EXCLUDED.password_hash, role = 'caa'`,
    [name, email, hash],
  );
  return true;
}

module.exports = { migrate, ensureCaaAccount };

// Uso directo: node src/migrate.js [--force]
if (require.main === module) {
  migrate({ force: process.argv.includes('--force') })
    .then((msg) => console.log(msg || 'La base ya estaba al día.'))
    .catch((err) => { console.error(err); process.exitCode = 1; })
    .finally(() => pool.end());
}
