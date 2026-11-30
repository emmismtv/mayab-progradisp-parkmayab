-- ParkMayab · Datos iniciales
-- Ejecutar después de schema.sql:
--   psql -U parkmayab -d parkmayab -f db/seed.sql
--
-- Cuenta de demostración: demo@anahuac.mx / ParkMayab2026
-- La cuenta de CAA no está aquí: la crea la API con CAA_EMAIL y CAA_PASSWORD.

CREATE EXTENSION IF NOT EXISTS pgcrypto;  -- crypt() genera hashes bcrypt compatibles con la API

-- 1) Edificio: 3 pisos × alas A y B × 10 cajones.
--    Accesibles (azules): cajones 1 y 2 del piso 1 y cajón 1 del piso 2.
--    Eléctricos (verdes): cajones 9 y 10 del piso 1 y cajón 10 del piso 2.
INSERT INTO slots (floor, wing, number, kind)
SELECT f, w, n,
       CASE
         WHEN (f = 1 AND n <= 2) OR (f = 2 AND n = 1)   THEN 'accessible'
         WHEN (f = 1 AND n >= 9) OR (f = 2 AND n = 10)  THEN 'electric'
         ELSE 'regular'
       END
FROM generate_series(1, 3) AS f,
     unnest(ARRAY['A', 'B']) AS w,
     generate_series(1, 10) AS n
ORDER BY f, w, n;

-- 2) Alumno de demostración con un vehículo.
INSERT INTO users (name, student_id, email, password_hash)
VALUES ('Alumno Demo', '00123456', 'demo@anahuac.mx', crypt('ParkMayab2026', gen_salt('bf', 10)));

INSERT INTO vehicles (user_id, plate, brand, model, color, year, is_electric, insurance_expires)
SELECT id, 'YUC-123-A', 'Nissan', 'Versa', 'Gris', 2021, FALSE, CURRENT_DATE + 180
FROM users WHERE email = 'demo@anahuac.mx';

-- 3) Otros alumnos que ya están estacionados, para que el edificio
--    tenga ocupación realista (aprox. 40 % de los cajones).
DROP TABLE IF EXISTS occupied;
CREATE TEMP TABLE occupied AS
SELECT id AS slot_id, row_number() OVER (ORDER BY id) AS rn
FROM slots
WHERE kind = 'regular'
  AND (floor * 31 + number * 17 + CASE WHEN wing = 'A' THEN 0 ELSE 5 END) % 10 < 4;

INSERT INTO users (name, student_id, email, password_hash)
SELECT 'Alumno ' || rn, 'OCC' || lpad(rn::text, 5, '0'), 'alumno' || rn || '@anahuac.mx',
       crypt('ParkMayab2026', gen_salt('bf', 4))
FROM occupied;

INSERT INTO vehicles (user_id, plate, brand, model, color, year, is_electric, insurance_expires)
SELECT u.id, 'YUC-' || lpad(o.rn::text, 3, '0') || '-B',
       (ARRAY['Mazda', 'Kia', 'Toyota', 'VW', 'Honda'])[1 + o.rn % 5],
       (ARRAY['3', 'Rio', 'Corolla', 'Jetta', 'Civic'])[1 + o.rn % 5],
       (ARRAY['Blanco', 'Negro', 'Rojo', 'Azul', 'Plata'])[1 + o.rn % 5],
       2015 + (o.rn % 10)::int, (o.rn % 7 = 0), CURRENT_DATE + 90
FROM occupied o
JOIN users u ON u.student_id = 'OCC' || lpad(o.rn::text, 5, '0');

INSERT INTO reservations (user_id, vehicle_id, plate, slot_id, status, estimated_hours,
                          lat, lng, distance_m, created_at, expires_at, checked_in_at)
SELECT u.id, v.id, v.plate, o.slot_id, 'used', 1 + (o.rn % 4)::int,
       21.1110, -89.6128, 0, now() - interval '1 hour', now() - interval '45 minutes',
       now() - interval '50 minutes'
FROM occupied o
JOIN users u ON u.student_id = 'OCC' || lpad(o.rn::text, 5, '0')
JOIN vehicles v ON v.user_id = u.id;

INSERT INTO gate_events (reservation_id, user_id, type, created_at)
SELECT r.id, r.user_id, 'entry', r.checked_in_at FROM reservations r;

-- 4) Avisos del campus para el carrusel.
INSERT INTO announcements (title, body, image, category, ends_at, priority) VALUES
  ('Bienvenido a ParkMayab', 'Aparta tu cajón antes de llegar y entra escaneando el QR de la pluma.', 'bienvenida.jpg', 'info', now() + interval '365 days', 3),
  ('Mantenimiento piso 3', 'El sábado se pintarán los cajones del ala B del piso 3.', 'mantenimiento.jpg', 'alerta', now() + interval '365 days', 2),
  ('Semana Anáhuac', 'Del 1 al 5 de diciembre habrá más visitantes: llega con tiempo.', 'evento.jpg', 'evento', now() + interval '365 days', 1),
  ('Cajones accesibles', 'Los cajones azules son para movilidad reducida. Solicita tu permiso a CAA desde la app.', 'accesible.jpg', 'info', now() + interval '365 days', 0),
  ('Cajones para eléctricos', 'Los cajones verdes son para vehículos eléctricos con permiso aprobado por CAA.', 'electricos.jpg', 'info', now() + interval '365 days', 0);
