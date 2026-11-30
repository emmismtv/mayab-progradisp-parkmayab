# ParkMayab API

API REST de ParkMayab: Node.js 22 + Express 5 + PostgreSQL 16.

- **Producción:** https://lightapps-parkmayab-api.e8y8er.easypanel.host/api
- **Cuenta de demostración:** `demo@anahuac.mx` / `ParkMayab2026`

## Estructura por capas

| Carpeta | Responsabilidad |
|---|---|
| `src/routes` | Controladores HTTP: leen la petición y responden JSON |
| `src/services` | Reglas de negocio y validación (zod) |
| `src/repositories` | Consultas SQL a PostgreSQL |
| `src/middleware` | Autenticación JWT y manejo de errores |
| `db/schema.sql` | Script de creación de la base de datos |
| `db/seed.sql` | Datos iniciales (cajones, alumno demo, avisos) |

Al arrancar, la API crea las tablas y los datos iniciales si la base está vacía.

## Ejecutar en local

```bash
docker compose up -d --build
curl http://localhost:3000/api/health
```

Pruebas de integración (recrean la base local):

```bash
npm install
npm test
```

## Endpoints

Todas las rutas empiezan con `/api`. Las marcadas con 🔒 requieren `Authorization: Bearer <token>`.

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado del servidor y la base |
| POST | `/auth/register` | Registro (correo `@anahuac.mx`) |
| POST | `/auth/login` | Inicio de sesión, devuelve token |
| GET 🔒 | `/me` | Datos del alumno |
| GET | `/announcements` | Avisos vigentes del campus |
| GET 🔒 | `/vehicles` | Vehículos del alumno |
| POST 🔒 | `/vehicles` | Registrar vehículo |
| PUT 🔒 | `/vehicles/:id` | Editar vehículo |
| DELETE 🔒 | `/vehicles/:id` | Borrar vehículo |
| GET 🔒 | `/slots?floor=N` | Cajones de un piso con su estado |
| GET 🔒 | `/slots/summary` | Lugares libres por piso |
| GET 🔒 | `/reservations?from=&to=` | Historial (filtro por fechas AAAA-MM-DD) |
| GET 🔒 | `/reservations/current` | Reserva vigente o `null` |
| POST 🔒 | `/reservations` | Apartar cajón |
| POST 🔒 | `/reservations/:id/checkin` | Entrada por la pluma (QR) |
| POST 🔒 | `/reservations/:id/checkout` | Salida del estacionamiento |
| DELETE 🔒 | `/reservations/:id` | Cancelar reserva |

Los errores tienen la forma `{ "error": { "code": "SLOT_TAKEN", "message": "…" } }`.

## Reglas de negocio

| Regla | Descripción |
|---|---|
| RN-01 | Solo se aparta a menos de 2 km del campus (salvo modo demostración) |
| RN-02 | Una sola reserva vigente por alumno |
| RN-03 | Un cajón no puede tener dos reservas vigentes (índice único + bloqueo de fila) |
| RN-04 | La reserva vence a los 15 minutos y libera el cajón |
| RN-05 | La pluma solo abre con su QR y una reserva vigente |
| RN-06 | La reserva usa uno de los vehículos del alumno |
| RN-07 | Los cajones accesibles solo se asignan a quien lo solicita |
| RN-08 | Solo correos institucionales `@anahuac.mx` |
| RN-09 | Contraseña de al menos 8 caracteres |
| RN-10 | No se borra el vehículo de la reserva en curso |
| RN-11 | No se aparta con el seguro del vehículo vencido |

## Variables de entorno

| Variable | Uso |
|---|---|
| `DATABASE_URL` | Conexión a PostgreSQL |
| `JWT_SECRET` | Firma de los tokens |
| `PORT` | Puerto HTTP (3000) |
| `CAMPUS_LAT`, `CAMPUS_LNG`, `CAMPUS_RADIUS_M` | Centro y radio de la geocerca |
| `ALLOW_DEMO` | Permite el modo demostración de la app |
