// Configuración leída de variables de entorno (con valores por defecto para desarrollo).
const env = process.env;

const config = {
  port: Number(env.PORT || 3000),
  databaseUrl: env.DATABASE_URL || 'postgres://parkmayab:parkmayab@localhost:5433/parkmayab',
  jwtSecret: env.JWT_SECRET || 'cambia-este-secreto-en-produccion',
  jwtExpiresIn: env.JWT_EXPIRES_IN || '7d',
  campus: {
    lat: Number(env.CAMPUS_LAT || 21.111),
    lng: Number(env.CAMPUS_LNG || -89.6128),
    radiusMeters: Number(env.CAMPUS_RADIUS_M || 2000),
  },
  reservationMinutes: Number(env.RESERVATION_MINUTES || 15),
  gateQr: env.GATE_QR || 'PARKMAYAB|ENTRADA-1',
  // Cuenta del personal de CAA (se crea o actualiza al arrancar si ambas existen).
  caa: {
    email: env.CAA_EMAIL || '',
    password: env.CAA_PASSWORD || '',
    name: env.CAA_NAME || 'Centro de Atención al Alumno',
  },
  // Permite el "modo demostración" de la app (apartar fuera del radio).
  allowDemo: (env.ALLOW_DEMO || 'true') === 'true',
};

module.exports = config;
