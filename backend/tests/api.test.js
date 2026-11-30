// Pruebas de integración de la API contra PostgreSQL real.
// Requiere la base de docker compose: `docker compose up -d db` y luego `npm test`.
// ATENCIÓN: borra y recrea la base de datos.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const request = require('supertest');
const { createApp } = require('../src/app');
const { migrate, ensureCaaAccount } = require('../src/migrate');
const { pool } = require('../src/db');

const app = createApp();
const CAMPUS = { lat: 21.111, lng: -89.6128 };
const MERIDA_CENTRO = { lat: 20.967, lng: -89.6237 };
const future = (days) => new Date(Date.now() + days * 864e5).toISOString().slice(0, 10);

async function newStudent(n) {
  const res = await request(app).post('/api/auth/register').send({
    name: `Alumno Prueba ${n}`, studentId: `T${Date.now()}${n}`.slice(-12),
    email: `prueba${n}.${Date.now()}@anahuac.mx`, password: 'secreto123',
  });
  assert.equal(res.status, 201, JSON.stringify(res.body));
  const auth = { Authorization: `Bearer ${res.body.token}` };
  const car = await request(app).post('/api/vehicles').set(auth).send({
    plate: `T${n}${Date.now()}`.slice(0, 10), brand: 'Kia', model: 'Rio', color: 'Rojo',
    year: 2020, isElectric: false, insuranceExpires: future(30),
  });
  assert.equal(car.status, 201, JSON.stringify(car.body));
  return { auth, vehicleId: car.body.id };
}

async function freeSlot(auth, floor = 2) {
  const res = await request(app).get(`/api/slots?floor=${floor}`).set(auth);
  return res.body.find((s) => s.status === 'free' && s.kind === 'regular');
}

const CAA = { email: 'caa.pruebas@anahuac.mx', password: 'caa-pruebas-123', name: 'CAA Pruebas' };

before(async () => {
  await migrate({ force: true });
  await ensureCaaAccount(CAA);
});
after(async () => { await pool.end(); });

test('el registro exige correo institucional y no permite duplicados', async () => {
  const bad = await request(app).post('/api/auth/register')
    .send({ name: 'Ana López', studentId: '00999', email: 'ana@gmail.com', password: 'secreto123' });
  assert.equal(bad.status, 400);
  assert.match(bad.body.error.message, /anahuac\.mx/);

  const body = { name: 'Ana López', studentId: '00999', email: 'ana@anahuac.mx', password: 'secreto123' };
  assert.equal((await request(app).post('/api/auth/register').send(body)).status, 201);
  assert.equal((await request(app).post('/api/auth/register').send(body)).status, 409);
});

test('login: credenciales correctas devuelven token; incorrectas, 401', async () => {
  const ok = await request(app).post('/api/auth/login').send({ email: 'demo@anahuac.mx', password: 'ParkMayab2026' });
  assert.equal(ok.status, 200);
  assert.ok(ok.body.token);
  const me = await request(app).get('/api/me').set({ Authorization: `Bearer ${ok.body.token}` });
  assert.equal(me.body.email, 'demo@anahuac.mx');

  const bad = await request(app).post('/api/auth/login').send({ email: 'demo@anahuac.mx', password: 'x' });
  assert.equal(bad.status, 401);
  assert.equal((await request(app).get('/api/slots?floor=1')).status, 401);
});

test('vehículos: valida año y fecha; CRUD completo', async () => {
  const { auth, vehicleId } = await newStudent('v');
  const badYear = await request(app).post('/api/vehicles').set(auth)
    .send({ plate: 'ABC-1234', brand: 'VW', model: 'Golf', color: 'Azul', year: 1950, insuranceExpires: future(5) });
  assert.equal(badYear.status, 400);

  const upd = await request(app).put(`/api/vehicles/${vehicleId}`).set(auth)
    .send({ plate: 'NEW-1234', brand: 'Kia', model: 'Rio', color: 'Negro', year: '2022', isElectric: true, insuranceExpires: future(60) });
  assert.equal(upd.status, 200);
  assert.equal(upd.body.isElectric, true);
  assert.equal(upd.body.year, 2022);

  assert.equal((await request(app).get('/api/vehicles').set(auth)).body.length, 1);
  assert.equal((await request(app).delete(`/api/vehicles/${vehicleId}`).set(auth)).status, 204);
});

test('RN-01: no se puede apartar a más de 2 km (salvo modo demostración)', async () => {
  const { auth, vehicleId } = await newStudent('g');
  const slot = await freeSlot(auth);
  const far = await request(app).post('/api/reservations').set(auth)
    .send({ slotId: slot.id, vehicleId, ...MERIDA_CENTRO });
  assert.equal(far.status, 403);
  assert.equal(far.body.error.code, 'OUT_OF_RANGE');

  const demo = await request(app).post('/api/reservations').set(auth)
    .send({ slotId: slot.id, vehicleId, ...MERIDA_CENTRO, demo: true });
  assert.equal(demo.status, 201);
});

const EVIDENCE = Buffer.alloc(300, 7).toString('base64'); // "foto" de prueba

async function caaAuth() {
  const res = await request(app).post('/api/auth/login').send({ email: CAA.email, password: CAA.password });
  assert.equal(res.status, 200);
  assert.equal(res.body.user.role, 'caa');
  return { Authorization: `Bearer ${res.body.token}` };
}

test('RN-02: una sola reserva vigente por alumno', async () => {
  const { auth, vehicleId } = await newStudent('u');
  assert.equal((await request(app).post('/api/reservations').set(auth)
    .send({ slotId: (await freeSlot(auth)).id, vehicleId, ...CAMPUS })).status, 201);
  const second = await request(app).post('/api/reservations').set(auth)
    .send({ slotId: (await freeSlot(auth)).id, vehicleId, ...CAMPUS });
  assert.equal(second.status, 409);
  assert.equal(second.body.error.code, 'HAS_RESERVATION');
});

test('RN-07 y RN-15: cajón accesible solo con permiso aprobado por CAA', async () => {
  const { auth, vehicleId } = await newStudent('a');
  const slots = (await request(app).get('/api/slots?floor=1').set(auth)).body;
  const blue = slots.find((s) => s.kind === 'accessible' && s.status === 'free');

  const denied = await request(app).post('/api/reservations').set(auth).send({ slotId: blue.id, vehicleId, ...CAMPUS });
  assert.equal(denied.status, 403);
  assert.equal(denied.body.error.code, 'PERMIT_REQUIRED');

  const permit = await request(app).post('/api/permits').set(auth)
    .send({ type: 'accessible', note: 'Credencial de movilidad', evidence: EVIDENCE });
  assert.equal(permit.status, 201);
  assert.equal(permit.body.status, 'pending');
  // RN-14: no se duplica la solicitud
  assert.equal((await request(app).post('/api/permits').set(auth)
    .send({ type: 'accessible', evidence: EVIDENCE })).status, 409);
  // Un alumno no puede aprobar
  assert.equal((await request(app).post(`/api/caa/permits/${permit.body.id}/approve`).set(auth)).status, 403);

  const caa = await caaAuth();
  const pending = (await request(app).get('/api/caa/permits?status=pending').set(caa)).body;
  assert.ok(pending.some((p) => p.id === permit.body.id));
  const img = await request(app).get(`/api/permits/${permit.body.id}/evidence`).set(caa);
  assert.equal(img.status, 200);
  assert.equal(img.headers['content-type'], 'image/jpeg');

  const approved = await request(app).post(`/api/caa/permits/${permit.body.id}/approve`).set(caa).send({});
  assert.equal(approved.body.status, 'approved');

  const ok = await request(app).post('/api/reservations').set(auth).send({ slotId: blue.id, vehicleId, ...CAMPUS });
  assert.equal(ok.status, 201);
  assert.equal(ok.body.slotKind, 'accessible');
});

test('RN-13: cajón eléctrico solo con eléctrico aprobado; el rechazo pide motivo', async () => {
  const { auth, vehicleId } = await newStudent('el');
  const green = (await request(app).get('/api/slots?floor=1').set(auth)).body
    .find((s) => s.kind === 'electric' && s.status === 'free');

  const notElectric = await request(app).post('/api/reservations').set(auth).send({ slotId: green.id, vehicleId, ...CAMPUS });
  assert.equal(notElectric.body.error.code, 'ELECTRIC_ONLY');
  assert.equal((await request(app).post('/api/permits').set(auth)
    .send({ type: 'electric', vehicleId, evidence: EVIDENCE })).body.error.code, 'NOT_ELECTRIC');

  await pool.query('UPDATE vehicles SET is_electric = TRUE WHERE id = $1', [vehicleId]);
  assert.equal((await request(app).post('/api/reservations').set(auth)
    .send({ slotId: green.id, vehicleId, ...CAMPUS })).body.error.code, 'PERMIT_REQUIRED');

  const caa = await caaAuth();
  const first = (await request(app).post('/api/permits').set(auth).send({ type: 'electric', vehicleId, evidence: EVIDENCE })).body;
  assert.equal((await request(app).post(`/api/caa/permits/${first.id}/reject`).set(caa).send({})).status, 400);
  const rejected = await request(app).post(`/api/caa/permits/${first.id}/reject`).set(caa).send({ note: 'Foto ilegible' });
  assert.equal(rejected.body.status, 'rejected');

  const second = (await request(app).post('/api/permits').set(auth).send({ type: 'electric', vehicleId, evidence: EVIDENCE })).body;
  await request(app).post(`/api/caa/permits/${second.id}/approve`).set(caa).send({ note: 'Tarjeta válida' });
  const mine = (await request(app).get('/api/permits').set(auth)).body;
  assert.deepEqual(mine.map((p) => p.status).sort(), ['approved', 'rejected']);

  const ok = await request(app).post('/api/reservations').set(auth).send({ slotId: green.id, vehicleId, ...CAMPUS });
  assert.equal(ok.status, 201);
});

test('RN-03: dos alumnos apartando el mismo cajón a la vez → solo uno lo obtiene', async () => {
  const a = await newStudent('c1');
  const b = await newStudent('c2');
  const slot = await freeSlot(a.auth, 3);
  const [ra, rb] = await Promise.all([
    request(app).post('/api/reservations').set(a.auth).send({ slotId: slot.id, vehicleId: a.vehicleId, ...CAMPUS }),
    request(app).post('/api/reservations').set(b.auth).send({ slotId: slot.id, vehicleId: b.vehicleId, ...CAMPUS }),
  ]);
  assert.deepEqual([ra.status, rb.status].sort(), [201, 409]);
});

test('RN-11: no se aparta con el seguro vencido', async () => {
  const { auth, vehicleId } = await newStudent('s');
  await pool.query('UPDATE vehicles SET insurance_expires = CURRENT_DATE - 1 WHERE id = $1', [vehicleId]);
  const res = await request(app).post('/api/reservations').set(auth)
    .send({ slotId: (await freeSlot(auth)).id, vehicleId, ...CAMPUS });
  assert.equal(res.status, 422);
  assert.equal(res.body.error.code, 'INSURANCE_EXPIRED');
});

test('RN-05: pluma con QR, salida y historial por fechas', async () => {
  const { auth, vehicleId } = await newStudent('q');
  const slot = await freeSlot(auth);
  const r = (await request(app).post('/api/reservations').set(auth).send({ slotId: slot.id, vehicleId, ...CAMPUS })).body;

  assert.equal((await request(app).post(`/api/reservations/${r.id}/checkin`).set(auth).send({ qr: 'OTRO' })).status, 400);
  const inn = await request(app).post(`/api/reservations/${r.id}/checkin`).set(auth).send({ qr: 'PARKMAYAB|ENTRADA-1' });
  assert.equal(inn.body.status, 'used');

  const mine = (await request(app).get(`/api/slots?floor=${slot.floor}`).set(auth)).body.find((s) => s.id === slot.id);
  assert.equal(mine.status, 'occupied');
  assert.equal(mine.mine, true);

  const out = await request(app).post(`/api/reservations/${r.id}/checkout`).set(auth);
  assert.equal(out.body.status, 'completed');

  const today = new Date().toISOString().slice(0, 10);
  const hist = await request(app).get(`/api/reservations?from=${today}&to=${today}`).set(auth);
  assert.equal(hist.body.length, 1);
  const none = await request(app).get('/api/reservations?from=2020-01-01&to=2020-01-31').set(auth);
  assert.equal(none.body.length, 0);
});

test('RN-04: la reserva vence a los 15 minutos y libera el cajón', async () => {
  const { auth, vehicleId } = await newStudent('e');
  const slot = await freeSlot(auth);
  const r = (await request(app).post('/api/reservations').set(auth).send({ slotId: slot.id, vehicleId, ...CAMPUS })).body;
  await pool.query("UPDATE reservations SET expires_at = now() - interval '1 minute' WHERE id = $1", [r.id]);

  assert.equal((await request(app).get('/api/reservations/current').set(auth)).body, null);
  const s = (await request(app).get(`/api/slots?floor=${slot.floor}`).set(auth)).body.find((x) => x.id === slot.id);
  assert.equal(s.status, 'free');
  const late = await request(app).post(`/api/reservations/${r.id}/checkin`).set(auth).send({ qr: 'PARKMAYAB|ENTRADA-1' });
  assert.equal(late.status, 410);
});
