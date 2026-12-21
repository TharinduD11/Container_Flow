// /api/users — user management (admin)
const router = require('express').Router();
const bcrypt = require('bcryptjs');
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit, paging } = require('../utils/helpers');

router.use(authenticate, authorize('admin'));

// GET /api/users?role=driver&search=&active=true
router.get('/', async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const where = [];
  const params = [];
  if (req.query.role) { params.push(req.query.role); where.push(`u.role = $${params.length}`); }
  if (req.query.active) { params.push(req.query.active === 'true'); where.push(`u.is_active = $${params.length}`); }
  if (req.query.search) {
    params.push(`%${req.query.search}%`);
    where.push(`(u.full_name ILIKE $${params.length} OR u.email ILIKE $${params.length})`);
  }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';

  const { rows } = await db.query(
    `SELECT u.id, u.full_name, u.email, u.phone, u.role, u.is_active, u.last_login_at, u.created_at,
            c.name AS company_name, COUNT(*) OVER()::int AS total
       FROM users u LEFT JOIN companies c ON c.id = u.company_id
       ${whereSql} ORDER BY u.created_at DESC LIMIT ${limit} OFFSET ${offset}`,
    params
  );
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

// POST /api/users — create another administrator  body: full_name, email, phone?, password
// (Managers and drivers register themselves through the mobile app.)
router.post('/', async (req, res) => {
  const { full_name, email, phone, password } = req.body || {};
  if (!full_name || !email || !password) throw new ApiError(400, 'full_name, email and password are required');
  if (String(password).length < 8) throw new ApiError(400, 'Password must be at least 8 characters');

  const { rows } = await db.query(
    `INSERT INTO users (full_name, email, phone, password_hash, role)
     VALUES ($1, $2, $3, $4, 'admin') RETURNING id, full_name, email, role, is_active, created_at`,
    [full_name, String(email).trim().toLowerCase(), phone || null, await bcrypt.hash(String(password), 10)]);
  await audit(req.user.id, 'Created admin account', 'user', rows[0].id, rows[0].full_name);
  res.status(201).json(rows[0]);
});

// PATCH /api/users/:id/active  body: { is_active }
router.patch('/:id/active', async (req, res) => {
  const id = Number(req.params.id);
  if (id === req.user.id) throw new ApiError(400, 'You cannot disable your own account');
  const isActive = Boolean(req.body?.is_active);

  const { rows } = await db.query(
    `UPDATE users SET is_active = $1, updated_at = NOW() WHERE id = $2
     RETURNING id, full_name, email, role, is_active`, [isActive, id]);
  if (!rows.length) throw new ApiError(404, 'User not found');

  await audit(req.user.id, isActive ? 'Enabled user' : 'Disabled user', 'user', id, rows[0].full_name);
  res.json(rows[0]);
});

module.exports = router;
