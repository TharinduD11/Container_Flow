// /api/incidents — emergency, delay and complaint reports
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit, notify, paging } = require('../utils/helpers');

router.use(authenticate);

// GET /api/incidents?status=open  (admin: all; manager: own company jobs; driver: own reports)
router.get('/', async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const where = [];
  const params = [];
  if (req.user.role === 'manager') { params.push(req.user.company_id); where.push(`j.company_id = $${params.length}`); }
  if (req.user.role === 'driver') { params.push(req.user.id); where.push(`i.reported_by = $${params.length}`); }
  if (req.query.status === 'open') where.push(`i.status <> 'resolved'`);
  else if (req.query.status) { params.push(req.query.status); where.push(`i.status = $${params.length}`); }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';

  const { rows } = await db.query(
    `SELECT i.*, j.job_code, c.name AS company_name, u.full_name AS reported_by_name,
            COUNT(*) OVER()::int AS total
       FROM incidents i
       LEFT JOIN jobs j ON j.id = i.job_id
       LEFT JOIN companies c ON c.id = j.company_id
       JOIN users u ON u.id = i.reported_by
       ${whereSql} ORDER BY i.created_at DESC LIMIT ${limit} OFFSET ${offset}`,
    params
  );
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

// POST /api/incidents (driver)  body: { job_id?, type, description?, latitude?, longitude? }
router.post('/', authorize('driver'), async (req, res) => {
  const { job_id, type, description, latitude, longitude } = req.body || {};
  if (!['accident', 'breakdown', 'load_issue', 'delay', 'other'].includes(type)) throw new ApiError(400, 'Invalid incident type');

  let job = null;
  if (job_id) {
    const j = await db.query('SELECT id, job_code, manager_id, status FROM jobs WHERE id = $1 AND driver_id = $2',
      [job_id, req.user.driver_id]);
    job = j.rows[0];
    if (!job) throw new ApiError(404, 'Job not found');
  }

  const { rows } = await db.query(
    `INSERT INTO incidents (job_id, reported_by, type, description, latitude, longitude)
     VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
    [job?.id || null, req.user.id, type, description || null, latitude || null, longitude || null]
  );

  if (job) {
    if (type === 'delay' && ['on_the_way', 'picked_up'].includes(job.status)) {
      await db.query(`UPDATE jobs SET status = 'delayed', updated_at = NOW() WHERE id = $1`, [job.id]);
      await db.query(`INSERT INTO job_events (job_id, status, note, created_by) VALUES ($1, 'delayed', $2, $3)`,
        [job.id, description || 'Delay reported', req.user.id]);
    }
    const urgent = ['accident', 'breakdown'].includes(type);
    await notify(job.manager_id, urgent ? 'Emergency alert' : 'Issue reported',
      `${req.user.full_name} reported ${type.replace('_', ' ')} on ${job.job_code}`, urgent ? 'emergency' : 'job');
  }
  await audit(req.user.id, 'Reported ' + (type === 'accident' ? 'emergency' : type.replace('_', ' ')), 'job', job?.id || null, job?.job_code || null);
  res.status(201).json(rows[0]);
});

// PATCH /api/incidents/:id/status (admin, manager)  body: { status: in_progress|resolved }
router.patch('/:id/status', authorize('admin', 'manager'), async (req, res) => {
  const { status } = req.body || {};
  if (!['in_progress', 'resolved', 'open'].includes(status)) throw new ApiError(400, 'Invalid status');

  const { rows } = await db.query(
    `UPDATE incidents SET status = $1::incident_status,
            resolved_by = CASE WHEN $1::text = 'resolved' THEN $2::int ELSE NULL END,
            resolved_at = CASE WHEN $1::text = 'resolved' THEN NOW() ELSE NULL END
      WHERE id = $3 RETURNING *`, [status, req.user.id, req.params.id]);
  if (!rows.length) throw new ApiError(404, 'Incident not found');
  await audit(req.user.id, status === 'resolved' ? 'Resolved incident' : 'Updated incident', 'incident', rows[0].id, rows[0].type);
  res.json(rows[0]);
});

module.exports = router;
