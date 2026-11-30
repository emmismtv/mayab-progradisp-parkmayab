const { ZodError } = require('zod');
const { AppError } = require('../errors');

// Convierte cualquier error en una respuesta JSON { error: { code, message } }.
// eslint-disable-next-line no-unused-vars
function errorHandler(err, _req, res, _next) {
  if (err instanceof AppError) {
    return res.status(err.status).json({ error: { code: err.code, message: err.message } });
  }
  if (err instanceof ZodError) {
    const issue = err.issues[0];
    const field = issue.path.join('.');
    return res.status(400).json({
      error: { code: 'VALIDATION', message: field ? `${field}: ${issue.message}` : issue.message },
    });
  }
  if (err.type === 'entity.too.large') {
    return res.status(413).json({ error: { code: 'TOO_LARGE', message: 'La foto es demasiado grande (máximo 3 MB).' } });
  }
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: { code: 'BAD_JSON', message: 'El cuerpo no es JSON válido.' } });
  }
  // 23505 = violación de índice único en PostgreSQL (dos reservas a la vez).
  if (err.code === '23505') {
    return res.status(409).json({ error: { code: 'CONFLICT', message: 'Ese registro ya existe o el cajón acaba de ser apartado.' } });
  }
  console.error(err);
  return res.status(500).json({ error: { code: 'INTERNAL', message: 'Error interno del servidor.' } });
}

module.exports = { errorHandler };
