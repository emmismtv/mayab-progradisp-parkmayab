const jwt = require('jsonwebtoken');
const config = require('../config');
const users = require('../repositories/userRepository');
const { unauthorized, forbidden } = require('../errors');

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

// Exige además un rol (p. ej. 'caa'). Se usa después de requireAuth.
function requireRole(role) {
  return async (req, _res, next) => {
    try {
      const user = await users.findById(req.userId);
      if (!user) return next(unauthorized());
      if (user.role !== role) return next(forbidden('FORBIDDEN', 'Solo el personal de CAA puede hacer esto.'));
      return next();
    } catch (err) {
      return next(err);
    }
  };
}

module.exports = { requireAuth, requireRole };
