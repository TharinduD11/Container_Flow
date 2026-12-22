// /api/jobs — transport jobs: create, assign, status updates, monitoring
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit, notify, paging } = require('../utils/helpers');
const { recommendDrivers } = require('../services/recommendation');

router.use(authenticate);

const JOB_SELECT = `
  SELECT j.*, c.name AS company_name, m.full_name AS manager_name,
         du.full_name AS driver_name, du.phone AS driver_phone, d.user_id AS driver_user_id,
         du.photo_updated_at AS driver_photo_updated_at,
         t.plate_number AS truck_plate
    FROM jobs j
    JOIN companies c ON c.id = j.company_id
    JOIN users m ON m.id = j.manager_id
    LEFT JOIN drivers d ON d.id = j.driver_id
    LEFT JOIN users du ON du.id = d.user_id
    LEFT JOIN trucks t ON t.id = j.truck_id`;

// Which jobs a user may see: admin all, manager own company, driver own jobs + open jobs.
function scope(user, params) {
  if (user.role === 'admin') return null;
  if (user.role === 'manager') { params.push(user.company_id); return `j.company_id = $${params.length}`; }
  params.push(user.driver_id);
  return `(j.driver_id = $${params.length} OR (j.status = 'pending' AND j.driver_id IS NULL))`;
}

async function loadJob(id, user) {
  const params = [id];
  const s = scope(user, params);
  const { rows } = await db.query(`${JOB_SELECT} WHERE j.id = $1 ${s ? `AND ${s}` : ''}`, params);
  if (!rows.length) throw new ApiError(404, 'Job not found');
  return rows[0];
}

async function addEvent(jobId, status, note, userId) {
  await db.query('INSERT INTO job_events (job_id, status, note, created_by) VALUES ($1, $2, $3, $4)',
    [jobId, status, note || null, userId]);
}

// GET /api/jobs?status=active|completed|<status>&search=
router.get('/', async (req, res) => {
  const { limit, offset, page } = paging(req.query);
  const params = [];
  const where = [];
  const s = scope(req.user, params);
  if (s) where.push(s);

  const st = req.query.status;
  if (st === 'active') where.push(`j.status IN ('assigned','accepted','on_the_way','picked_up','delayed')`);
  else if (st === 'completed') where.push(`j.status IN ('delivered','completed')`);
  else if (st) { params.push(st); where.push(`j.status = $${params.length}`); }
  if (req.query.search) {
    params.push(`%${req.query.search}%`);
    const p = `$${params.length}`;
    where.push(`(j.job_code ILIKE ${p} OR j.pickup_location ILIKE ${p} OR j.delivery_location ILIKE ${p} OR j.container_number ILIKE ${p})`);
  }

  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const { rows } = await db.query(
    `SELECT *, COUNT(*) OVER()::int AS total FROM (${JOB_SELECT} ${whereSql}) x
      ORDER BY pickup_time DESC LIMIT ${limit} OFFSET ${offset}`,
    params
  );
  res.json({ data: rows.map(({ total, ...r }) => r), total: rows[0]?.total || 0, page, limit });
});

// GET /api/jobs/live (manager) — active jobs with the driver's latest position (for the live map)
router.get('/live', authorize('manager'), async (req, res) => {
  const params = [];
  const s = scope(req.user, params);
  const { rows } = await db.query(
    `SELECT j.id, j.job_code, j.status, j.pickup_location, j.delivery_location, j.pickup_time,
            j.pickup_latitude, j.pickup_longitude, j.delivery_latitude, j.delivery_longitude,
            c.name AS company_name, du.full_name AS driver_name, t.plate_number AS truck_plate,
            COALESCE(l.latitude, d.last_latitude)   AS latitude,
            COALESCE(l.longitude, d.last_longitude) AS longitude,
            l.speed_kmh, l.recorded_at
       FROM jobs j
       JOIN companies c ON c.id = j.company_id
       LEFT JOIN drivers d ON d.id = j.driver_id
       LEFT JOIN users du ON du.id = d.user_id
       LEFT JOIN trucks t ON t.id = j.truck_id
       LEFT JOIN LATERAL (SELECT latitude, longitude, speed_kmh, recorded_at FROM locations
                           WHERE job_id = j.id ORDER BY recorded_at DESC LIMIT 1) l ON TRUE
      WHERE j.status IN ('accepted','on_the_way','picked_up','delayed') ${s ? `AND ${s}` : ''}
      ORDER BY j.status = 'delayed' DESC, j.pickup_time`,
    params);
  res.json({ data: rows });
});

// GET /api/jobs/:id — job with timeline, incidents and (not for admins) the latest location
router.get('/:id', async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  const showLocation = req.user.role !== 'admin';
  const [events, location, incidents, rating] = await Promise.all([
    db.query(`SELECT e.status, e.note, e.created_at, u.full_name AS by_name
                FROM job_events e LEFT JOIN users u ON u.id = e.created_by
               WHERE e.job_id = $1 ORDER BY e.created_at`, [job.id]),
    showLocation
      ? db.query(`SELECT latitude, longitude, speed_kmh, recorded_at FROM locations
                   WHERE job_id = $1 ORDER BY recorded_at DESC LIMIT 1`, [job.id])
      : { rows: [] },
    db.query(`SELECT id, type, description, status, created_at FROM incidents WHERE job_id = $1 ORDER BY created_at DESC`, [job.id]),
    db.query('SELECT score, comment, created_at FROM ratings WHERE job_id = $1', [job.id]),
  ]);
  const body = { ...job, events: events.rows, incidents: incidents.rows, rating: rating.rows[0] || null };
  if (showLocation) body.last_location = location.rows[0] || null;
  res.json(body);
});

// GET /api/jobs/:id/recommendations?truck_id= (manager)
// Drivers ranked for this job, with a 0–100 score and the reasons; also who was left out and why.
router.get('/:id/recommendations', authorize('manager'), async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  const truckId = Number(req.query.truck_id) || job.truck_id || null;
  res.json(await recommendDrivers(job, req.user, truckId));
});

// PUT /api/jobs/:id/rating (manager)  body: { score 1–5, comment? }
// The manager rates the driver after delivery; one rating per job, which can be changed later.
router.put('/:id/rating', authorize('manager'), async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  if (!['delivered', 'completed'].includes(job.status)) throw new ApiError(400, 'A driver can be rated after the job is delivered');
  if (!job.driver_id) throw new ApiError(400, 'This job has no driver');
  const score = Number(req.body?.score);
  if (!Number.isInteger(score) || score < 1 || score > 5) throw new ApiError(400, 'Rating must be from 1 to 5 stars');
  const comment = typeof req.body?.comment === 'string' && req.body.comment.trim() ? req.body.comment.trim().slice(0, 500) : null;

  const { rows } = await db.query(
    `INSERT INTO ratings (job_id, driver_id, manager_id, score, comment) VALUES ($1, $2, $3, $4, $5)
     ON CONFLICT (job_id) DO UPDATE SET score = $4, comment = $5, manager_id = $3
     RETURNING score, comment, created_at, (xmax = 0) AS is_new`,
    [job.id, job.driver_id, req.user.id, score, comment]);
  const { is_new: isNew, ...rating } = rows[0];

  if (isNew && job.driver_user_id) {
    await notify(job.driver_user_id, `You were rated ${score} star${score > 1 ? 's' : ''}`,
      `${job.job_code}${comment ? `: "${comment}"` : ''}`, 'rating');
  }
  await audit(req.user.id, isNew ? 'Rated driver' : 'Changed driver rating', 'job', job.id, job.job_code,
    { driver: job.driver_name, score });
  res.json(rating);
});

// POST /api/jobs/:id/location (driver)  body: { latitude, longitude, speed_kmh? }
// The driver app sends its position during an active job; managers see it on the live map.
router.post('/:id/location', authorize('driver'), async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  if (job.driver_id !== req.user.driver_id) throw new ApiError(403, 'This job is assigned to another driver');
  if (!['accepted', 'on_the_way', 'picked_up', 'delayed'].includes(job.status)) {
    throw new ApiError(400, 'Location is only recorded during an active job');
  }
  const lat = Number(req.body?.latitude);
  const lng = Number(req.body?.longitude);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
    throw new ApiError(400, 'Valid latitude and longitude are required');
  }
  const speed = Number.isFinite(Number(req.body?.speed_kmh)) ? Number(req.body.speed_kmh) : null;

  await db.query('INSERT INTO locations (job_id, driver_id, latitude, longitude, speed_kmh) VALUES ($1, $2, $3, $4, $5)',
    [job.id, req.user.driver_id, lat, lng, speed]);
  await db.query('UPDATE drivers SET last_latitude = $1, last_longitude = $2, updated_at = NOW() WHERE id = $3',
    [lat, lng, req.user.driver_id]);
  res.status(201).json({ ok: true });
});

// POST /api/jobs (manager) — create a transport job
router.post('/', authorize('manager'), async (req, res) => {
  const b = req.body || {};
  if (!b.pickup_location || !b.delivery_location || !b.pickup_time) {
    throw new ApiError(400, 'pickup_location, delivery_location and pickup_time are required');
  }
  const c = await db.query('SELECT status FROM companies WHERE id = $1', [req.user.company_id]);
  if (c.rows[0]?.status !== 'approved') throw new ApiError(403, 'Your company must be approved before creating jobs');

  const year = new Date().getFullYear();
  const seq = await db.query(
    `SELECT COALESCE(MAX(SPLIT_PART(job_code, '-', 3)::int), 0) + 1 AS n FROM jobs WHERE job_code LIKE $1`, [`JOB-${year}-%`]);
  const jobCode = `JOB-${year}-${String(seq.rows[0].n).padStart(3, '0')}`;

  const { rows } = await db.query(
    `INSERT INTO jobs (job_code, company_id, manager_id, container_number, container_size_ft, load_weight_kg,
                       cargo_description, pickup_location, pickup_latitude, pickup_longitude,
                       delivery_location, delivery_latitude, delivery_longitude, pickup_time, price_lkr, notes)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16) RETURNING *`,
    [jobCode, req.user.company_id, req.user.id, b.container_number || null, b.container_size_ft || 40,
     b.load_weight_kg || null, b.cargo_description || null, b.pickup_location, b.pickup_latitude || null,
     b.pickup_longitude || null, b.delivery_location, b.delivery_latitude || null, b.delivery_longitude || null,
     b.pickup_time, b.price_lkr || null, b.notes || null]
  );
  await addEvent(rows[0].id, 'pending', 'Job created', req.user.id);
  await audit(req.user.id, 'Created job', 'job', rows[0].id, jobCode);
  res.status(201).json(rows[0]);
});

// PATCH /api/jobs/:id/assign (manager)  body: { driver_id, truck_id? }
// The driver must be approved and have no expired documents.
router.patch('/:id/assign', authorize('manager'), async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  if (!['pending', 'assigned'].includes(job.status)) throw new ApiError(400, `Cannot assign a job that is ${job.status}`);

  const { driver_id, truck_id } = req.body || {};
  const d = await db.query(
    `SELECT d.id, d.user_id, d.verification_status, u.full_name,
            EXISTS (SELECT 1 FROM documents x WHERE x.driver_id = d.id AND x.expiry_date < CURRENT_DATE) AS has_expired
       FROM drivers d JOIN users u ON u.id = d.user_id WHERE d.id = $1`, [driver_id]);
  const driver = d.rows[0];
  if (!driver) throw new ApiError(404, 'Driver not found');
  if (driver.verification_status !== 'approved') throw new ApiError(400, 'Driver is not verified');
  if (driver.has_expired) throw new ApiError(400, 'Driver has an expired document');

  if (truck_id) {
    const t = await db.query('SELECT id FROM trucks WHERE id = $1 AND company_id = $2', [truck_id, req.user.company_id]);
    if (!t.rowCount) throw new ApiError(400, 'Truck not found in your company');
  }

  const { rows } = await db.query(
    `UPDATE jobs SET driver_id = $1, truck_id = COALESCE($2, truck_id), status = 'assigned', updated_at = NOW()
      WHERE id = $3 RETURNING *`, [driver.id, truck_id || null, job.id]);
  await addEvent(job.id, 'assigned', `Assigned to ${driver.full_name}`, req.user.id);
  await notify(driver.user_id, 'New job assigned', `${job.job_code}: ${job.pickup_location} → ${job.delivery_location}`, 'job');
  await audit(req.user.id, 'Assigned driver', 'job', job.id, job.job_code, { driver: driver.full_name });
  res.json(rows[0]);
});

// Allowed status changes per role.
const DRIVER_FLOW = {
  accepted: ['assigned', 'pending'],
  declined: ['assigned'],
  on_the_way: ['accepted', 'delayed'],
  picked_up: ['on_the_way', 'delayed'],
  delayed: ['on_the_way', 'picked_up'],
  delivered: ['picked_up', 'delayed'],
};
const MANAGER_FLOW = {
  completed: ['delivered'],
  cancelled: ['pending', 'assigned', 'accepted'],
};

// PATCH /api/jobs/:id/status  body: { status, note?, seal_number?, receiver_name? }
router.patch('/:id/status', authorize('driver', 'manager', 'admin'), async (req, res) => {
  const job = await loadJob(req.params.id, req.user);
  const { status, note, seal_number, receiver_name } = req.body || {};
  const flow = req.user.role === 'driver' ? DRIVER_FLOW : MANAGER_FLOW;
  if (!flow[status]) throw new ApiError(400, `You cannot set status '${status}'`);
  if (!flow[status].includes(job.status)) throw new ApiError(400, `Cannot change from ${job.status} to ${status}`);

  if (req.user.role === 'driver') {
    const d = await db.query('SELECT verification_status FROM drivers WHERE id = $1', [req.user.driver_id]);
    if (d.rows[0].verification_status !== 'approved') throw new ApiError(403, 'Only verified drivers can accept jobs');
    if (job.driver_id && job.driver_id !== req.user.driver_id) throw new ApiError(403, 'This job is assigned to another driver');
    if (status === 'picked_up' && !seal_number) throw new ApiError(400, 'seal_number is required to confirm pickup');
  }

  let sql;
  let params;
  if (status === 'declined') {
    sql = `UPDATE jobs SET status = 'pending', driver_id = NULL, updated_at = NOW() WHERE id = $1 RETURNING *`;
    params = [job.id];
  } else {
    sql = `UPDATE jobs SET status = $2::job_status, updated_at = NOW(),
             driver_id    = COALESCE(driver_id, $3),
             seal_number  = COALESCE($4, seal_number),
             receiver_name = COALESCE($5, receiver_name),
             picked_up_at = CASE WHEN $2::text = 'picked_up' THEN NOW() ELSE picked_up_at END,
             delivered_at = CASE WHEN $2::text = 'delivered' THEN NOW() ELSE delivered_at END
           WHERE id = $1 RETURNING *`;
    params = [job.id, status, req.user.driver_id || null, seal_number || null, receiver_name || null];
  }
  const { rows } = await db.query(sql, params);

  await addEvent(job.id, status === 'declined' ? 'pending' : status, note || (status === 'declined' ? 'Driver declined' : null), req.user.id);
  if (req.user.role === 'driver') {
    await notify(job.manager_id, `Job ${job.job_code} update`, `Status changed to ${status.replace('_', ' ')}`, 'job');
  } else if (status === 'cancelled' && job.driver_user_id) {
    await notify(job.driver_user_id, `Job ${job.job_code} cancelled`, 'The manager cancelled this job', 'job');
  }
  await audit(req.user.id, `Job ${status.replace('_', ' ')}`, 'job', job.id, job.job_code);
  res.json(rows[0]);
});

module.exports = router;
