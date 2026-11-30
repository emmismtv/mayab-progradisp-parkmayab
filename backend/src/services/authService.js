const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const config = require('../config');
const users = require('../repositories/userRepository');
const { conflict, unauthorized, notFound } = require('../errors');

// RN-08: solo correos institucionales. RN-09: contraseña de 8+ caracteres.
const registerSchema = z.object({
  name: z.string().trim().min(3, 'escribe tu nombre completo').max(120),
  studentId: z.string().trim().regex(/^[A-Za-z0-9]{5,20}$/, 'matrícula inválida'),
  email: z.string().trim().toLowerCase()
    .regex(/^[^\s@]+@anahuac\.mx$/, 'usa tu correo institucional @anahuac.mx'),
  password: z.string().min(8, 'la contraseña debe tener al menos 8 caracteres').max(72),
});

const loginSchema = z.object({
  email: z.string().trim().toLowerCase().min(3),
  password: z.string().min(1),
});

const sign = (user) => jwt.sign({ sub: String(user.id) }, config.jwtSecret, { expiresIn: config.jwtExpiresIn });

async function register(body) {
  const data = registerSchema.parse(body);
  const taken = await users.existsByEmailOrStudentId(data.email, data.studentId);
  if (taken) {
    throw conflict('ACCOUNT_EXISTS', taken.email_taken
      ? 'Ya existe una cuenta con ese correo.'
      : 'Ya existe una cuenta con esa matrícula.');
  }
  const passwordHash = await bcrypt.hash(data.password, 10);
  const user = await users.create({ ...data, passwordHash });
  return { token: sign(user), user };
}

async function login(body) {
  const { email, password } = loginSchema.parse(body);
  const found = await users.findByEmail(email);
  if (!found || !(await bcrypt.compare(password, found.passwordHash))) {
    throw unauthorized('Correo o contraseña incorrectos.');
  }
  const { passwordHash, ...user } = found;
  return { token: sign(user), user };
}

async function me(userId) {
  const user = await users.findById(userId);
  if (!user) throw notFound('La cuenta ya no existe.');
  return user;
}

module.exports = { register, login, me };
