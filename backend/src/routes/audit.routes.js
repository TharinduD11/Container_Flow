// /api/audit-log — read-only list of recorded actions (admin)
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { paging } = require('../utils/helpers');

router.use(authenticate, authorize('admin'));

// GET /api/audit-log?search=
router.get('/', async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const params = [];
  let whereSql = '';
  if (req.query.search) {
    params.push(`%${req.query.search}%`);
    whereSql = `WHERE a.action ILIKE $1 OR a.target_label ILIKE $1 OR u.full_name ILIKE $1`;
  }
  const { rows } = await db.query(
    `SELECT a.id, a.action, a.target_type, a.target_id, a.target_label, a.details, a.created_at,
            u.full_name AS user_name, u.role AS user_role, COUNT(*) OVER()::int AS total
       FROM audit_log a LEFT JOIN users u ON u.id = a.user_id
       ${whereSql} ORDER BY a.created_at DESC LIMIT ${limit} OFFSET ${offset}`,
    params);
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

module.exports = router;
