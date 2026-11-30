const { pool } = require('../db');

// Avisos vigentes, del más importante al menos importante.
async function listActive() {
  const { rows } = await pool.query(
    `SELECT id, title, body, image, category, starts_at, ends_at
     FROM announcements
     WHERE now() BETWEEN starts_at AND ends_at
     ORDER BY priority DESC, starts_at DESC`,
  );
  return rows.map((r) => ({
    id: r.id,
    title: r.title,
    body: r.body,
    imageUrl: r.image ? `/static/announcements/${r.image}` : null,
    category: r.category,
    startsAt: r.starts_at,
    endsAt: r.ends_at,
  }));
}

module.exports = { listActive };
