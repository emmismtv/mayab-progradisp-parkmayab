const config = require('./config');
const { createApp } = require('./app');
const { migrate } = require('./migrate');

// Punto de entrada: prepara la base (si está vacía) y levanta el servidor HTTP.
async function main() {
  const created = await migrate();
  if (created) console.log('Base de datos inicializada (schema.sql + seed.sql).');
  createApp().listen(config.port, () => {
    console.log(`ParkMayab API escuchando en el puerto ${config.port}`);
  });
}

main().catch((err) => {
  console.error('No se pudo iniciar la API:', err);
  process.exit(1);
});
