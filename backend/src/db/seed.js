// Resets the database and creates the first admin account: npm run db:seed
// WARNING: deletes all existing rows. Companies, drivers, jobs and incidents
// are added later through the mobile app, so no other data is inserted here.
const bcrypt = require('bcryptjs');
const { pool } = require('../config/db');

const ADMIN_NAME = process.env.ADMIN_NAME || 'System Admin';
const ADMIN_EMAIL = process.env.ADMIN_EMAIL;
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD;

(async () => {
  if (!ADMIN_EMAIL || !ADMIN_PASSWORD) throw new Error('Set ADMIN_EMAIL and ADMIN_PASSWORD in .env');
  const c = await pool.connect();

  try {
    await c.query('BEGIN');
    await c.query(`TRUNCATE recommendation_settings, audit_log, notifications, incidents, ratings, locations, job_events, documents,
                   jobs, trucks, drivers, users, companies RESTART IDENTITY CASCADE`);

    const hash = await bcrypt.hash(ADMIN_PASSWORD, 10);
    await c.query(
      `INSERT INTO users (full_name, email, password_hash, role) VALUES ($1, $2, $3, 'admin')`,
      [ADMIN_NAME, ADMIN_EMAIL.toLowerCase(), hash]
    );

    await c.query('COMMIT');
    console.log(`Database reset. Admin account: ${ADMIN_EMAIL}`);
  } catch (err) {
    await c.query('ROLLBACK');
    throw err;
  } finally {
    c.release();
    await pool.end();
  }
})().catch((err) => {
  console.error('Seed failed:', err.message);
  process.exit(1);
});
