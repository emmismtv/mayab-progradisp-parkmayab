const config = require('./config');
const { createApp } = require('./app');
const { migrate, ensureCaaAccount } = require('./migrate');

// Punto de entrada: prepara la base (si está vacía) y levanta el servidor HTTP.
async function main() {
  const result = await migrate();
  if (result) console.log(result);
  if (await ensureCaaAccount()) console.log('Cuenta de CAA lista.');
  createApp().listen(config.port, () => {
    console.log(`ParkMayab API escuchando en el puerto ${config.port}`);
  });
}

main().catch((err) => {
  console.error('No se pudo iniciar la API:', err);
  process.exit(1);
});
