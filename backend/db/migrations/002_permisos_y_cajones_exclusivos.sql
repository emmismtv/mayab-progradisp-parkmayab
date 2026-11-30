-- Migración 2: cajones exclusivos (accesibles y eléctricos), permisos
-- autorizados por CAA y rol de usuario. Se aplica sobre una base creada con
-- la versión 1 del esquema; una base nueva ya nace con estos cambios.

-- Rol de usuario
ALTER TABLE users ADD COLUMN IF NOT EXISTS role VARCHAR(10) NOT NULL DEFAULT 'student'
  CHECK (role IN ('student', 'caa'));

-- Tipo de cajón (reemplaza la columna accessible)
ALTER TABLE slots ADD COLUMN IF NOT EXISTS kind VARCHAR(10) NOT NULL DEFAULT 'regular'
  CHECK (kind IN ('regular', 'accessible', 'electric'));
UPDATE slots SET kind = 'accessible' WHERE (floor = 1 AND number <= 2) OR (floor = 2 AND number = 1);
UPDATE slots SET kind = 'electric'   WHERE (floor = 1 AND number >= 9) OR (floor = 2 AND number = 10);

-- Los alumnos de ejemplo que estaban en un cajón ahora exclusivo se retiran.
UPDATE reservations r SET status = 'completed', checked_out_at = now()
FROM slots s, users u
WHERE r.slot_id = s.id AND r.user_id = u.id
  AND s.kind <> 'regular' AND r.status IN ('active', 'used') AND u.student_id LIKE 'OCC%';

DROP VIEW IF EXISTS slot_status;
ALTER TABLE slots DROP COLUMN IF EXISTS accessible;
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

-- Permisos para cajones exclusivos
CREATE TABLE IF NOT EXISTS permits (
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
  CHECK ((type = 'electric') = (vehicle_id IS NOT NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS permits_one_open
  ON permits(user_id, type, COALESCE(vehicle_id, 0)) WHERE status IN ('pending', 'approved');
CREATE INDEX IF NOT EXISTS permits_status_idx ON permits(status, created_at);

-- La cuenta de CAA la crea la API al arrancar con CAA_EMAIL y CAA_PASSWORD.

-- Avisos
UPDATE announcements
SET body = 'Los cajones azules son para movilidad reducida. Solicita tu permiso a CAA desde la app.'
WHERE image = 'accesible.jpg';
INSERT INTO announcements (title, body, image, category, ends_at, priority)
SELECT 'Cajones para eléctricos', 'Los cajones verdes son para vehículos eléctricos con permiso aprobado por CAA.',
       'electricos.jpg', 'info', now() + interval '365 days', 0
WHERE NOT EXISTS (SELECT 1 FROM announcements WHERE image = 'electricos.jpg');
