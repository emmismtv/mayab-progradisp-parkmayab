const path = require('path');
const express = require('express');
const cors = require('cors');
const routes = require('./routes');
const { errorHandler } = require('./middleware/errorHandler');

// Construye la aplicación Express (separada de server.js para poder probarla).
function createApp() {
  const app = express();
  app.disable('x-powered-by');
  app.use(cors());
  // 5 MB para admitir la foto del comprobante de los permisos (base64).
  app.use(express.json({ limit: '5mb' }));
  app.use('/static', express.static(path.join(__dirname, '..', 'public'), { maxAge: '1d' }));
  app.use('/api', routes);
  app.use((_req, res) => res.status(404).json({ error: { code: 'NOT_FOUND', message: 'Ruta no encontrada.' } }));
  app.use(errorHandler);
  return app;
}

module.exports = { createApp };
