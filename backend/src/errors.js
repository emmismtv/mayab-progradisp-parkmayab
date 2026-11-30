// Error de negocio con código HTTP y un mensaje apto para mostrarse al alumno.
class AppError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const badRequest = (code, msg) => new AppError(400, code, msg);
const unauthorized = (msg = 'Inicia sesión para continuar.') => new AppError(401, 'UNAUTHORIZED', msg);
const forbidden = (code, msg) => new AppError(403, code, msg);
const notFound = (msg) => new AppError(404, 'NOT_FOUND', msg);
const conflict = (code, msg) => new AppError(409, code, msg);
const gone = (code, msg) => new AppError(410, code, msg);
const unprocessable = (code, msg) => new AppError(422, code, msg);

module.exports = { AppError, badRequest, unauthorized, forbidden, notFound, conflict, gone, unprocessable };
