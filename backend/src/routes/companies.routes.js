// /api/companies — transport company applications and management
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit, notify, paging } = require('../utils/helpers');

router.use(authenticate);

// GET /api/companies?status=pending,under_review&search=  (admin: all; others: approved only, for driver sign-up)
router.get('/', async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const where = [];
  const params = [];

  if (req.user.role !== 'admin') where.push(`c.status = 'approved'`);
  else if (req.query.status) { params.push(String(req.query.status).split(',')); where.push(`c.status::text = ANY($${params.length})`); }
  if (req.query.search) { params.push(`%${req.query.search}%`); where.push(`c.name ILIKE $${params.length}`); }

  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const { rows } = await db.query(
    `SELECT c.*,
            (SELECT COUNT(*) FROM drivers d WHERE d.company_id = c.id)::int AS driver_count,
            (SELECT COUNT(*) FROM trucks t  WHERE t.company_id = c.id)::int AS truck_count,
            (SELECT COUNT(*) FROM jobs j    WHERE j.company_id = c.id)::int AS job_count,
            COUNT(*) OVER()::int AS total
       FROM companies c ${whereSql}
      ORDER BY c.created_at DESC LIMIT ${limit} OFFSET ${offset}`,
    params
  );
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

// GET /api/companies/:id — company with managers and documents (admin or own manager)
router.get('/:id', async (req, res) => {
  const id = Number(req.params.id);
  if (req.user.role !== 'admin' && req.user.company_id !== id) throw new ApiError(403, 'Not allowed');

  const c = await db.query('SELECT * FROM companies WHERE id = $1', [id]);
  if (!c.rowCount) throw new ApiError(404, 'Company not found');

  const [managers, documents] = await Promise.all([
    db.query(`SELECT id, full_name, email, phone, is_active FROM users WHERE company_id = $1 AND role = 'manager'`, [id]),
    db.query(`SELECT id, type, original_name, expiry_date, status, uploaded_at FROM documents WHERE company_id = $1 ORDER BY uploaded_at`, [id]),
  ]);
  res.json({ ...c.rows[0], managers: managers.rows, documents: documents.rows });
});

// PATCH /api/companies/:id/status  body: { status: approved|rejected|info_requested|under_review, reason? }
router.patch('/:id/status', authorize('admin'), async (req, res) => {
  const { status, reason } = req.body || {};
  if (!['approved', 'rejected', 'info_requested', 'under_review'].includes(status)) throw new ApiError(400, 'Invalid status');
  if (['rejected', 'info_requested'].includes(status) && !reason) throw new ApiError(400, 'A reason is required');

  const { rows } = await db.query(
    `UPDATE companies SET status = $1, rejection_reason = $2, updated_at = NOW() WHERE id = $3 RETURNING *`,
    [status, reason || null, req.params.id]
  );
  if (!rows.length) throw new ApiError(404, 'Company not found');
  const company = rows[0];

  // When a company is approved, its documents are accepted too.
  if (status === 'approved') {
    await db.query(`UPDATE documents SET status = 'accepted', reviewed_by = $1, reviewed_at = NOW() WHERE company_id = $2`,
      [req.user.id, company.id]);
  }

  const managers = await db.query(`SELECT id FROM users WHERE company_id = $1 AND role = 'manager'`, [company.id]);
  const msg = { approved: 'Your company has been approved.', rejected: `Your company application was rejected: ${reason}`,
    info_requested: `More information is needed: ${reason}`, under_review: 'Your company application is under review.' }[status];
  for (const m of managers.rows) await notify(m.id, 'Company application update', msg, 'verification');

  const label = { approved: 'Approved company', rejected: 'Rejected company', info_requested: 'Requested company information', under_review: 'Started company review' }[status];
  await audit(req.user.id, label, 'company', company.id, company.name, reason ? { reason } : null);
  res.json(company);
});

module.exports = router;
