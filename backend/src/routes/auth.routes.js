// /api/auth — registration, login, current user
const router = require('express').Router();
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const fs = require('fs');
const path = require('path');
const db = require('../config/db');
const upload = require('../middleware/upload');
const { authenticate } = require('../middleware/auth');
const { ApiError, audit } = require('../utils/helpers');

const signToken = (user) =>
  jwt.sign({ id: user.id, role: user.role }, process.env.JWT_SECRET, {
    expiresIn: process.env.JWT_EXPIRES_IN || '7d',
  });

const publicUser = (u) => ({
  id: u.id, full_name: u.full_name, email: u.email, phone: u.phone,
  role: u.role, company_id: u.company_id,
});

// POST /api/auth/register  (mobile app: drivers and managers only)
// Driver  body: full_name, email, phone, nic_number, password, licence_number, licence_class, experience_years, company_id?
// Manager body: full_name, email, phone, nic_number, password, company_name, registration_number, company_address?
router.post('/register', async (req, res) => {
  const b = req.body || {};
  const role = b.role;
  if (!['driver', 'manager'].includes(role)) throw new ApiError(400, 'role must be driver or manager');
  if (!b.full_name || !b.email || !b.password) throw new ApiError(400, 'full_name, email and password are required');
  if (String(b.password).length < 8) throw new ApiError(400, 'Password must be at least 8 characters');

  const email = String(b.email).trim().toLowerCase();
  const exists = await db.query('SELECT 1 FROM users WHERE email = $1', [email]);
  if (exists.rowCount) throw new ApiError(409, 'An account with this email already exists');

  const client = await db.pool.connect();
  try {
    await client.query('BEGIN');
    let companyId = null;

    if (role === 'manager') {
      if (!b.company_name) throw new ApiError(400, 'company_name is required for managers');
      const c = await client.query(
        `INSERT INTO companies (name, registration_number, address, phone, email)
         VALUES ($1, $2, $3, $4, $5) RETURNING id`,
        [b.company_name, b.registration_number || null, b.company_address || null, b.phone || null, email]
      );
      companyId = c.rows[0].id;
    } else if (b.company_id) {
      companyId = Number(b.company_id);
    }

    const hash = await bcrypt.hash(String(b.password), 10);
    const u = await client.query(
      `INSERT INTO users (full_name, email, phone, nic_number, password_hash, role, company_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
      [b.full_name, email, b.phone || null, b.nic_number || null, hash, role, companyId]
    );
    const user = u.rows[0];

    if (role === 'driver') {
      await client.query(
        `INSERT INTO drivers (user_id, company_id, licence_number, licence_class, experience_years)
         VALUES ($1, $2, $3, $4, $5)`,
        [user.id, companyId, b.licence_number || null, b.licence_class || null, Number(b.experience_years) || 0]
      );
    }

    await client.query('COMMIT');
    await audit(user.id, role === 'driver' ? 'Driver registered' : 'Company application received',
      role === 'driver' ? 'driver' : 'company', role === 'driver' ? user.id : companyId,
      role === 'driver' ? user.full_name : b.company_name);

    res.status(201).json({ token: signToken(user), user: publicUser(user) });
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
});

// POST /api/auth/login   body: email, password
router.post('/login', async (req, res) => {
  const { email, password } = req.body || {};
  if (!email || !password) throw new ApiError(400, 'Email and password are required');

  const { rows } = await db.query('SELECT * FROM users WHERE email = $1', [String(email).trim().toLowerCase()]);
  const user = rows[0];
  if (!user || !(await bcrypt.compare(String(password), user.password_hash))) {
    throw new ApiError(401, 'Incorrect email or password');
  }
  if (!user.is_active) throw new ApiError(403, 'This account has been disabled');

  await db.query('UPDATE users SET last_login_at = NOW() WHERE id = $1', [user.id]);
  res.json({ token: signToken(user), user: publicUser(user) });
});

// GET /api/auth/me
router.get('/me', authenticate, async (req, res) => {
  const { rows } = await db.query(
    `SELECT u.id, u.full_name, u.email, u.phone, u.nic_number, u.role, u.company_id, u.photo_updated_at, u.created_at,
            c.name AS company_name, c.status AS company_status, c.rejection_reason AS company_note,
            d.id AS driver_id, d.verification_status, d.verification_note, d.is_available, d.licence_number, d.licence_class, d.experience_years
       FROM users u
       LEFT JOIN companies c ON c.id = u.company_id
       LEFT JOIN drivers d ON d.user_id = u.id
      WHERE u.id = $1`,
    [req.user.id]
  );
  res.json(rows[0]);
});

// PATCH /api/auth/password   body: current_password, new_password
router.patch('/password', authenticate, async (req, res) => {
  const { current_password, new_password } = req.body || {};
  if (!current_password || !new_password) throw new ApiError(400, 'Current and new password are required');
  if (String(new_password).length < 8) throw new ApiError(400, 'New password must be at least 8 characters');

  const { rows } = await db.query('SELECT password_hash FROM users WHERE id = $1', [req.user.id]);
  if (!(await bcrypt.compare(String(current_password), rows[0].password_hash))) {
    throw new ApiError(400, 'Current password is incorrect');
  }
  await db.query('UPDATE users SET password_hash = $1, updated_at = NOW() WHERE id = $2',
    [await bcrypt.hash(String(new_password), 10), req.user.id]);
  await audit(req.user.id, 'Changed password', 'user', req.user.id, req.user.full_name);
  res.json({ message: 'Password updated' });
});

// PATCH /api/auth/me   body: full_name?, phone?  — edit your own name and phone number
router.patch('/me', authenticate, async (req, res) => {
  const b = req.body || {};
  const name = b.full_name === undefined ? null : String(b.full_name).trim();
  const phone = b.phone === undefined ? null : String(b.phone).trim();
  if (name !== null && name.length < 2) throw new ApiError(400, 'Enter your full name');
  if (phone !== null && phone && !/^\+?[0-9 ]{9,15}$/.test(phone)) throw new ApiError(400, 'Enter a valid phone number');
  await db.query(
    `UPDATE users SET full_name = COALESCE($1, full_name), phone = CASE WHEN $2::text IS NULL THEN phone ELSE NULLIF($2, '') END,
            updated_at = NOW() WHERE id = $3`, [name, phone, req.user.id]);
  await audit(req.user.id, 'Updated profile', 'user', req.user.id, name || req.user.full_name);
  res.json({ message: 'Profile updated' });
});

// ---------- Profile photo ----------
const UPLOADS = path.join(__dirname, '..', '..', 'uploads');
const removeFile = (file) => file && fs.unlink(path.join(UPLOADS, path.basename(file)), () => {});

// PUT /api/auth/me/photo  (multipart: photo — JPG or PNG, max 5 MB)
router.put('/me/photo', authenticate, upload.single('photo'), async (req, res) => {
  if (!req.file) throw new ApiError(400, 'photo is required');
  if (!['.jpg', '.jpeg', '.png'].includes(path.extname(req.file.originalname).toLowerCase())) {
    removeFile(req.file.filename);
    throw new ApiError(400, 'The photo must be a JPG or PNG image');
  }
  const old = await db.query('SELECT photo_path FROM users WHERE id = $1', [req.user.id]);
  const { rows } = await db.query(
    'UPDATE users SET photo_path = $1, photo_updated_at = NOW() WHERE id = $2 RETURNING photo_updated_at',
    [req.file.filename, req.user.id]);
  removeFile(old.rows[0]?.photo_path);
  res.json(rows[0]);
});

// DELETE /api/auth/me/photo
router.delete('/me/photo', authenticate, async (req, res) => {
  const old = await db.query('SELECT photo_path FROM users WHERE id = $1', [req.user.id]);
  await db.query('UPDATE users SET photo_path = NULL, photo_updated_at = NULL WHERE id = $1', [req.user.id]);
  removeFile(old.rows[0]?.photo_path);
  res.json({ message: 'Photo removed' });
});

// GET /api/auth/photo/:userId — any signed-in user can see profile photos (drivers, managers, admins)
router.get('/photo/:userId', authenticate, async (req, res) => {
  const { rows } = await db.query('SELECT photo_path FROM users WHERE id = $1', [req.params.userId]);
  if (!rows[0]?.photo_path) throw new ApiError(404, 'No photo');
  res.sendFile(path.join(UPLOADS, path.basename(rows[0].photo_path)), { headers: { 'Cache-Control': 'private, max-age=86400' } });
});

module.exports = router;
