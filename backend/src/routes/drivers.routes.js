// /api/drivers — driver list, profile and verification
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit, notify, paging } = require('../utils/helpers');

router.use(authenticate);

const DRIVER_SELECT = `
  SELECT d.*, u.full_name, u.email, u.phone, u.nic_number, u.is_active, u.photo_updated_at,
         c.name AS company_name,
         COALESCE(ROUND((SELECT AVG(score) FROM ratings r WHERE r.driver_id = d.id)::numeric, 1), 0)::float AS avg_rating,
         (SELECT COUNT(*) FROM jobs j WHERE j.driver_id = d.id AND j.status IN ('delivered','completed'))::int AS completed_trips,
         EXISTS (SELECT 1 FROM jobs j WHERE j.driver_id = d.id
                   AND j.status IN ('accepted','on_the_way','picked_up','delayed')) AS on_trip
    FROM drivers d
    JOIN users u ON u.id = d.user_id
    LEFT JOIN companies c ON c.id = d.company_id`;

// GET /api/drivers?status=pending,under_review&search=&available=true
// admin: all drivers; manager: own company drivers + approved independent drivers
router.get('/', authorize('admin', 'manager'), async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const where = [];
  const params = [];

  if (req.user.role === 'manager') {
    params.push(req.user.company_id);
    where.push(`(d.company_id = $${params.length} OR (d.company_id IS NULL AND d.verification_status = 'approved'))`);
  }
  if (req.query.status) { params.push(String(req.query.status).split(',')); where.push(`d.verification_status::text = ANY($${params.length})`); }
  if (req.query.available === 'true') where.push('d.is_available = TRUE');
  if (req.query.search) { params.push(`%${req.query.search}%`); where.push(`(u.full_name ILIKE $${params.length} OR u.email ILIKE $${params.length})`); }

  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const { rows } = await db.query(
    `SELECT *, COUNT(*) OVER()::int AS total FROM (${DRIVER_SELECT} ${whereSql}) x
      ORDER BY created_at DESC LIMIT ${limit} OFFSET ${offset}`,
    params
  );
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

// GET /api/drivers/:id — profile, documents and recent ratings
router.get('/:id', async (req, res) => {
  const { rows } = await db.query(`${DRIVER_SELECT} WHERE d.id = $1`, [req.params.id]);
  const driver = rows[0];
  if (!driver) throw new ApiError(404, 'Driver not found');
  if (req.user.role === 'driver' && req.user.driver_id !== driver.id) throw new ApiError(403, 'Not allowed');

  const [documents, ratings] = await Promise.all([
    db.query(`SELECT id, type, original_name, expiry_date, status, uploaded_at,
                     (expiry_date IS NOT NULL AND expiry_date < CURRENT_DATE) AS expired
                FROM documents WHERE driver_id = $1 ORDER BY uploaded_at`, [driver.id]),
    db.query(`SELECT r.score, r.comment, r.created_at, j.job_code
                FROM ratings r JOIN jobs j ON j.id = r.job_id
               WHERE r.driver_id = $1 ORDER BY r.created_at DESC LIMIT 10`, [driver.id]),
  ]);
  res.json({ ...driver, documents: documents.rows, ratings: ratings.rows });
});

// PATCH /api/drivers/:id/verification  body: { status: approved|rejected|info_requested|under_review, note? }
// Only approved drivers can accept jobs (Functional requirement 2).
router.patch('/:id/verification', authorize('admin'), async (req, res) => {
  const { status, note } = req.body || {};
  if (!['approved', 'rejected', 'info_requested', 'under_review'].includes(status)) throw new ApiError(400, 'Invalid status');
  if (['rejected', 'info_requested'].includes(status) && !note) throw new ApiError(400, 'A reason is required');

  const { rows } = await db.query(
    `UPDATE drivers SET verification_status = $1::approval_status, verification_note = $2, verified_by = $3,
            verified_at = NOW(), updated_at = NOW(),
            is_available = CASE WHEN $1::text = 'approved' THEN is_available ELSE FALSE END
      WHERE id = $4 RETURNING *`,
    [status, note || null, req.user.id, req.params.id]
  );
  const driver = rows[0];
  if (!driver) throw new ApiError(404, 'Driver not found');

  if (status === 'approved') {
    await db.query(`UPDATE documents SET status = 'accepted', reviewed_by = $1, reviewed_at = NOW()
                     WHERE driver_id = $2 AND status = 'to_review'`, [req.user.id, driver.id]);
  }

  const u = await db.query('SELECT full_name FROM users WHERE id = $1', [driver.user_id]);
  const msg = { approved: 'You are verified and can now accept jobs.', rejected: `Your application was rejected: ${note}`,
    info_requested: `More information is needed: ${note}`, under_review: 'Your application is under review.' }[status];
  await notify(driver.user_id, 'Verification update', msg, 'verification');

  const label = { approved: 'Approved driver', rejected: 'Rejected driver', info_requested: 'Driver asked for more information', under_review: 'Started driver review' }[status];
  await audit(req.user.id, label, 'driver', driver.id, u.rows[0].full_name, note ? { note } : null);
  res.json(driver);
});

// PATCH /api/drivers/me/availability  body: { is_available }  (driver app toggle)
router.patch('/me/availability', authorize('driver'), async (req, res) => {
  const d = await db.query('SELECT verification_status FROM drivers WHERE id = $1', [req.user.driver_id]);
  if (req.body?.is_available && d.rows[0].verification_status !== 'approved') {
    throw new ApiError(403, 'Only verified drivers can become available');
  }
  const { rows } = await db.query(
    'UPDATE drivers SET is_available = $1, updated_at = NOW() WHERE id = $2 RETURNING id, is_available',
    [Boolean(req.body?.is_available), req.user.driver_id]
  );
  res.json(rows[0]);
});

module.exports = router;
