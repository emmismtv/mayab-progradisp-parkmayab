const { Router } = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const auth = require('../services/authService');
const vehicles = require('../services/vehicleService');
const slots = require('../services/slotService');
const reservations = require('../services/reservationService');
const permits = require('../services/permitService');
const announcements = require('../repositories/announcementRepository');
const { pool } = require('../db');
const { badRequest } = require('../errors');

// Controladores delgados: leen la petición, llaman al servicio y responden JSON.
const router = Router();

const idParam = (req) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) throw badRequest('BAD_ID', 'Identificador inválido.');
  return id;
};

router.get('/health', async (_req, res) => {
  await pool.query('SELECT 1');
  res.json({ status: 'ok', time: new Date().toISOString() });
});

// ---- Autenticación
router.post('/auth/register', async (req, res) => res.status(201).json(await auth.register(req.body)));
router.post('/auth/login', async (req, res) => res.json(await auth.login(req.body)));
router.get('/me', requireAuth, async (req, res) => res.json(await auth.me(req.userId)));

// ---- Avisos (públicos)
router.get('/announcements', async (_req, res) => res.json(await announcements.listActive()));

// ---- Vehículos
router.get('/vehicles', requireAuth, async (req, res) => res.json(await vehicles.list(req.userId)));
router.post('/vehicles', requireAuth, async (req, res) => res.status(201).json(await vehicles.create(req.userId, req.body)));
router.put('/vehicles/:id', requireAuth, async (req, res) => res.json(await vehicles.update(req.userId, idParam(req), req.body)));
router.delete('/vehicles/:id', requireAuth, async (req, res) => {
  await vehicles.remove(req.userId, idParam(req));
  res.status(204).end();
});

// ---- Cajones
router.get('/slots', requireAuth, async (req, res) => res.json(await slots.byFloor(req.userId, req.query)));
router.get('/slots/summary', requireAuth, async (_req, res) => res.json(await slots.summary()));

// ---- Reservas
router.get('/reservations', requireAuth, async (req, res) => res.json(await reservations.history(req.userId, req.query)));
router.get('/reservations/current', requireAuth, async (req, res) => res.json((await reservations.current(req.userId)) ?? null));
router.post('/reservations', requireAuth, async (req, res) => res.status(201).json(await reservations.create(req.userId, req.body)));
router.post('/reservations/:id/checkin', requireAuth, async (req, res) => res.json(await reservations.checkIn(req.userId, idParam(req), req.body)));
router.post('/reservations/:id/checkout', requireAuth, async (req, res) => res.json(await reservations.checkOut(req.userId, idParam(req))));
router.delete('/reservations/:id', requireAuth, async (req, res) => res.json(await reservations.cancel(req.userId, idParam(req))));

// ---- Permisos para cajones exclusivos (alumno)
router.get('/permits', requireAuth, async (req, res) => res.json(await permits.mine(req.userId)));
router.post('/permits', requireAuth, async (req, res) => res.status(201).json(await permits.submit(req.userId, req.body)));
router.get('/permits/:id/evidence', requireAuth, async (req, res) => {
  const file = await permits.evidence(req.userId, idParam(req));
  res.set('Cache-Control', 'private, max-age=300').type(file.evidence_mime).send(file.evidence);
});

// ---- Panel CAA
const caa = [requireAuth, requireRole('caa')];
router.get('/caa/permits', ...caa, async (req, res) => res.json(await permits.listForReview(req.query.status)));
router.post('/caa/permits/:id/approve', ...caa, async (req, res) => res.json(await permits.review(req.userId, idParam(req), true, req.body)));
router.post('/caa/permits/:id/reject', ...caa, async (req, res) => res.json(await permits.review(req.userId, idParam(req), false, req.body)));

module.exports = router;
