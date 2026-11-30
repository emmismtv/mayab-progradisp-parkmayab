-- ParkMayab · Esquema de la base de datos (PostgreSQL 16)
-- Ejecutar: psql -U parkmayab -d parkmayab -f db/schema.sql
-- Crea las tablas desde cero (borra las existentes).

DROP TABLE IF EXISTS schema_version CASCADE;
DROP TABLE IF EXISTS permits CASCADE;
DROP TABLE IF EXISTS gate_events CASCADE;
DROP TABLE IF EXISTS reservations CASCADE;
DROP TABLE IF EXISTS vehicles CASCADE;
DROP TABLE IF EXISTS slots CASCADE;
DROP TABLE IF EXISTS announcements CASCADE;
DROP TABLE IF EXISTS users CASCADE;

-- Usuarios. RN-08: solo correos institucionales @anahuac.mx.
-- role: 'student' (alumno) o 'caa' (personal de CAA que autoriza permisos).
CREATE TABLE users (
  id            SERIAL PRIMARY KEY,
  name          VARCHAR(120) NOT NULL,
  student_id    VARCHAR(20)  NOT NULL UNIQUE,
  email         VARCHAR(160) NOT NULL UNIQUE CHECK (email ILIKE '%@anahuac.mx'),
  password_hash VARCHAR(100) NOT NULL,
  role          VARCHAR(10)  NOT NULL DEFAULT 'student' CHECK (role IN ('student', 'caa')),
  created_at    TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Vehículos de cada alumno. RN-06: toda reserva usa uno de estos vehículos.
CREATE TABLE vehicles (
  id                SERIAL PRIMARY KEY,
  user_id           INTEGER      NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  plate             VARCHAR(12)  NOT NULL UNIQUE,
  brand             VARCHAR(40)  NOT NULL,
  model             VARCHAR(40)  NOT NULL,
  color             VARCHAR(30)  NOT NULL,
  year              SMALLINT     NOT NULL CHECK (year BETWEEN 1980 AND 2100),
  is_electric       BOOLEAN      NOT NULL DEFAULT FALSE,
  insurance_expires DATE         NOT NULL,
  created_at        TIMESTAMPTZ  NOT NULL DEFAULT now()
);
CREATE INDEX vehicles_user_idx ON vehicles(user_id);

-- Cajones del edificio de estacionamiento (3 pisos × 2 alas × 10 cajones).
-- El estado (libre/apartado/ocupado) no se guarda aquí: se calcula a partir
-- de las reservas vigentes, así todos los alumnos ven lo mismo.
CREATE TABLE slots (
  id     SERIAL PRIMARY KEY,
  floor  SMALLINT    NOT NULL CHECK (floor BETWEEN 1 AND 10),
  wing   CHAR(1)     NOT NULL CHECK (wing IN ('A', 'B')),
  number SMALLINT    NOT NULL CHECK (number BETWEEN 1 AND 99),
  -- regular, accessible (movilidad reducida, azul) o electric (vehículo eléctrico, verde)
  kind   VARCHAR(10) NOT NULL DEFAULT 'regular' CHECK (kind IN ('regular', 'accessible', 'electric')),
  UNIQUE (floor, wing, number)
);

-- Reservas. Ciclo de vida: active → used → completed; active → expired | cancelled.
CREATE TABLE reservations (
  id               SERIAL PRIMARY KEY,
  user_id          INTEGER      NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  -- Si el alumno borra el vehículo, el historial conserva las placas.
  vehicle_id       INTEGER      REFERENCES vehicles(id) ON DELETE SET NULL,
  plate            VARCHAR(12)  NOT NULL,
  slot_id          INTEGER      NOT NULL REFERENCES slots(id),
  status           VARCHAR(10)  NOT NULL DEFAULT 'active'
                     CHECK (status IN ('active', 'used', 'completed', 'expired', 'cancelled')),
  estimated_hours  SMALLINT     NOT NULL DEFAULT 2 CHECK (estimated_hours BETWEEN 1 AND 12),
  needs_accessible BOOLEAN      NOT NULL DEFAULT FALSE,
  note             VARCHAR(500),
  lat              DOUBLE PRECISION NOT NULL,
  lng              DOUBLE PRECISION NOT NULL,
  distance_m       INTEGER      NOT NULL,
  created_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
  expires_at       TIMESTAMPTZ  NOT NULL,
  checked_in_at    TIMESTAMPTZ,
  checked_out_at   TIMESTAMPTZ
);
-- RN-03: un cajón no puede tener dos reservas vigentes al mismo tiempo.
CREATE UNIQUE INDEX reservations_one_per_slot
  ON reservations(slot_id) WHERE status IN ('active', 'used');
-- RN-02: un alumno no puede tener dos reservas vigentes al mismo tiempo.
CREATE UNIQUE INDEX reservations_one_per_user
  ON reservations(user_id) WHERE status IN ('active', 'used');
CREATE INDEX reservations_user_created_idx ON reservations(user_id, created_at DESC);

-- Bitácora de la pluma: cada entrada y salida del estacionamiento.
CREATE TABLE gate_events (
  id             SERIAL PRIMARY KEY,
  reservation_id INTEGER     NOT NULL REFERENCES reservations(id) ON DELETE CASCADE,
  user_id        INTEGER     NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type           VARCHAR(5)  NOT NULL CHECK (type IN ('entry', 'exit')),
  gate           VARCHAR(20) NOT NULL DEFAULT 'ENTRADA-1',
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Avisos del campus que se muestran en el carrusel de la app.
CREATE TABLE announcements (
  id         SERIAL PRIMARY KEY,
  title      VARCHAR(80)  NOT NULL,
  body       VARCHAR(240) NOT NULL,
  image      VARCHAR(120),
  category   VARCHAR(20)  NOT NULL DEFAULT 'info'
               CHECK (category IN ('info', 'alerta', 'evento')),
  starts_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
  ends_at    TIMESTAMPTZ  NOT NULL,
  priority   SMALLINT     NOT NULL DEFAULT 0
);

-- Permisos para cajones exclusivos. El alumno sube una foto del comprobante
-- (credencial de movilidad reducida o tarjeta de circulación del eléctrico)
-- y alguien de CAA lo aprueba o rechaza.
CREATE TABLE permits (
  id            SERIAL PRIMARY KEY,
  user_id       INTEGER      NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type          VARCHAR(10)  NOT NULL CHECK (type IN ('accessible', 'electric')),
  vehicle_id    INTEGER      REFERENCES vehicles(id) ON DELETE CASCADE,
  status        VARCHAR(10)  NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  note          VARCHAR(300),
  evidence      BYTEA        NOT NULL,
  evidence_mime VARCHAR(40)  NOT NULL,
  reviewer_id   INTEGER      REFERENCES users(id),
  review_note   VARCHAR(300),
  created_at    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  reviewed_at   TIMESTAMPTZ,
  -- El permiso de eléctrico es por vehículo; el de movilidad reducida, por alumno.
  CHECK ((type = 'electric') = (vehicle_id IS NOT NULL))
);
-- RN-14: una sola solicitud pendiente o aprobada por tipo (y por vehículo).
CREATE UNIQUE INDEX permits_one_open
  ON permits(user_id, type, COALESCE(vehicle_id, 0)) WHERE status IN ('pending', 'approved');
CREATE INDEX permits_status_idx ON permits(status, created_at);

-- Vista con el estado calculado de cada cajón (la usa GET /slots).
CREATE VIEW slot_status AS
SELECT s.id, s.floor, s.wing, s.number, s.kind,
       CASE
         WHEN r.status = 'used'   THEN 'occupied'
         WHEN r.status = 'active' THEN 'reserved'
         ELSE 'free'
       END AS status,
       r.user_id AS holder_id
FROM slots s
LEFT JOIN reservations r
  ON r.slot_id = s.id AND r.status IN ('active', 'used');

-- Versión del esquema (la API aplica las migraciones pendientes al arrancar).
CREATE TABLE schema_version (version INTEGER NOT NULL);
INSERT INTO schema_version VALUES (2);
