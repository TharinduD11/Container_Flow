// /api/trucks — company trucks (manager manages own; admin can view all)
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit } = require('../utils/helpers');

router.use(authenticate, authorize('admin', 'manager'));

// GET /api/trucks?status=available
router.get('/', async (req, res) => {
  const where = [];
  const params = [];
  if (req.user.role === 'manager') { params.push(req.user.company_id); where.push(`t.company_id = $${params.length}`); }
  if (req.query.status) { params.push(req.query.status); where.push(`t.status = $${params.length}`); }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const { rows } = await db.query(
    `SELECT t.*, c.name AS company_name FROM trucks t JOIN companies c ON c.id = t.company_id ${whereSql} ORDER BY t.plate_number`,
    params);
  res.json({ data: rows });
});

// POST /api/trucks (manager)  body: { plate_number, model?, container_capacity_ft?, required_licence_class? }
router.post('/', authorize('manager'), async (req, res) => {
  const b = req.body || {};
  if (!b.plate_number) throw new ApiError(400, 'plate_number is required');
  const { rows } = await db.query(
    `INSERT INTO trucks (company_id, plate_number, model, container_capacity_ft, required_licence_class)
     VALUES ($1, $2, $3, $4, $5) RETURNING *`,
    [req.user.company_id, b.plate_number.toUpperCase(), b.model || null, b.container_capacity_ft || 40, b.required_licence_class || 'CE']);
  await audit(req.user.id, 'Added truck', 'truck', rows[0].id, rows[0].plate_number);
  res.status(201).json(rows[0]);
});

// PATCH /api/trucks/:id (manager)  body: any of { model, container_capacity_ft, required_licence_class, status }
router.patch('/:id', authorize('manager'), async (req, res) => {
  const b = req.body || {};
  const { rows } = await db.query(
    `UPDATE trucks SET model = COALESCE($1, model), container_capacity_ft = COALESCE($2, container_capacity_ft),
            required_licence_class = COALESCE($3, required_licence_class), status = COALESCE($4, status), updated_at = NOW()
      WHERE id = $5 AND company_id = $6 RETURNING *`,
    [b.model ?? null, b.container_capacity_ft ?? null, b.required_licence_class ?? null, b.status ?? null,
     req.params.id, req.user.company_id]);
  if (!rows.length) throw new ApiError(404, 'Truck not found');
  res.json(rows[0]);
});

module.exports = router;
