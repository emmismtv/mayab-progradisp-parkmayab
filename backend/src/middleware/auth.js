const jwt = require('jsonwebtoken');
const config = require('../config');
const { unauthorized } = require('../errors');

// Exige un token "Authorization: Bearer <jwt>" y deja el id del alumno en req.userId.
function requireAuth(req, _res, next) {
  const header = req.get('authorization') || '';
  const [scheme, token] = header.split(' ');
  if (scheme !== 'Bearer' || !token) return next(unauthorized());
  try {
    const payload = jwt.verify(token, config.jwtSecret);
    req.userId = Number(payload.sub);
    return next();
  } catch {
    return next(unauthorized('Tu sesión expiró. Vuelve a iniciar sesión.'));
  }
}

module.exports = { requireAuth };
