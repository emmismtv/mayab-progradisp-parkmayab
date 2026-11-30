const { Pool, types } = require('pg');
const config = require('./config');

// Las columnas DATE se devuelven como texto 'YYYY-MM-DD' (sin corrimiento por zona horaria).
types.setTypeParser(1082, (value) => value);

// Un solo pool de conexiones para toda la API.
const pool = new Pool({ connectionString: config.databaseUrl, max: 10 });

/**
 * Ejecuta `work` dentro de una transacción. Si algo falla se hace ROLLBACK,
 * de modo que una reserva nunca queda a medias.
 */
async function transaction(work) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await work(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

module.exports = { pool, transaction };
