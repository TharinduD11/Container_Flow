// /api/dashboard — admin overview, reports and global search
const router = require('express').Router();
const db = require('../config/db');
const { authenticate, authorize } = require('../middleware/auth');

router.use(authenticate, authorize('admin'));

const ACTIVE = `('assigned','accepted','on_the_way','picked_up','delayed')`;
const PENDING_REVIEW = `('pending','under_review','info_requested')`;

// GET /api/dashboard/overview — everything the Overview page needs in one call
router.get('/overview', async (req, res) => {
  const [stats, approvals, alerts, byStatus, activity, trend] = await Promise.all([
    db.query(`
      SELECT
        (SELECT COUNT(*) FROM companies WHERE status = 'approved')::int              AS registered_companies,
        (SELECT COUNT(*) FROM companies WHERE status IN ${PENDING_REVIEW})::int      AS companies_awaiting,
        (SELECT COUNT(*) FROM drivers   WHERE verification_status = 'approved')::int AS verified_drivers,
        (SELECT COUNT(*) FROM drivers   WHERE verification_status IN ${PENDING_REVIEW})::int AS drivers_in_queue,
        (SELECT COUNT(*) FROM jobs      WHERE status IN ${ACTIVE})::int              AS jobs_in_progress,
        (SELECT COUNT(*) FROM jobs      WHERE status = 'delayed')::int               AS jobs_delayed,
        (SELECT COUNT(*) FROM incidents WHERE status <> 'resolved')::int             AS open_incidents`),
    db.query(`
      SELECT * FROM (
        SELECT 'company' AS type, c.id, c.name, c.created_at AS submitted_at, c.status::text AS status
          FROM companies c WHERE c.status IN ${PENDING_REVIEW}
        UNION ALL
        SELECT CASE WHEN d.company_id IS NULL THEN 'independent_driver' ELSE 'driver' END,
               d.id, u.full_name, d.created_at, d.verification_status::text
          FROM drivers d JOIN users u ON u.id = d.user_id
         WHERE d.verification_status IN ${PENDING_REVIEW}
      ) t ORDER BY submitted_at ASC LIMIT 5`),
    db.query(`
      SELECT i.id, i.type, i.status, i.created_at, j.job_code, c.name AS company_name
        FROM incidents i
        LEFT JOIN jobs j ON j.id = i.job_id
        LEFT JOIN companies c ON c.id = j.company_id
       WHERE i.status <> 'resolved'
       ORDER BY i.created_at DESC LIMIT 4`),
    db.query(`
      SELECT
        COUNT(*) FILTER (WHERE status = 'pending')::int                                   AS pending,
        COUNT(*) FILTER (WHERE status IN ('assigned','accepted','on_the_way','picked_up'))::int AS active,
        COUNT(*) FILTER (WHERE status IN ('delivered','completed'))::int                  AS completed,
        COUNT(*) FILTER (WHERE status = 'delayed')::int                                   AS delayed,
        COUNT(*) FILTER (WHERE status = 'cancelled')::int                                 AS cancelled
      FROM jobs`),
    db.query(`
      SELECT a.id, a.action, a.target_label, a.created_at, u.full_name AS user_name, u.role AS user_role
        FROM audit_log a LEFT JOIN users u ON u.id = a.user_id
       ORDER BY a.created_at DESC LIMIT 5`),
    db.query(`
      SELECT TO_CHAR(day, 'YYYY-MM-DD') AS day,
             (SELECT COUNT(*) FROM jobs j WHERE j.pickup_time::date = day)::int AS scheduled,
             (SELECT COUNT(*) FROM jobs j WHERE j.delivered_at::date = day)::int AS delivered
        FROM generate_series(CURRENT_DATE - 6, CURRENT_DATE, INTERVAL '1 day') AS day`),
  ]);

  res.json({
    stats: stats.rows[0],
    pending_approvals: approvals.rows,
    alerts: alerts.rows,
    jobs_by_status: byStatus.rows[0],
    recent_activity: activity.rows,
    jobs_last_7_days: trend.rows,
  });
});

// GET /api/dashboard/reports — summary data for the Reports page
router.get('/reports', async (req, res) => {
  const [monthly, topDrivers, expiring, perCompany] = await Promise.all([
    db.query(`
      SELECT TO_CHAR(DATE_TRUNC('month', pickup_time), 'YYYY-MM') AS month,
             COUNT(*)::int AS total,
             COUNT(*) FILTER (WHERE status IN ('delivered','completed'))::int AS completed,
             COALESCE(SUM(price_lkr) FILTER (WHERE status IN ('delivered','completed')), 0)::float AS revenue_lkr
        FROM jobs
       WHERE pickup_time >= NOW() - INTERVAL '12 months'
       GROUP BY 1 ORDER BY 1`),
    db.query(`
      SELECT d.id, u.full_name, ROUND(AVG(r.score)::numeric, 2)::float AS avg_rating, COUNT(r.id)::int AS ratings,
             (SELECT COUNT(*) FROM jobs j WHERE j.driver_id = d.id AND j.status IN ('delivered','completed'))::int AS completed_jobs
        FROM drivers d JOIN users u ON u.id = d.user_id
        JOIN ratings r ON r.driver_id = d.id
       GROUP BY d.id, u.full_name
       ORDER BY avg_rating DESC, ratings DESC LIMIT 5`),
    db.query(`
      SELECT doc.id, doc.type, doc.expiry_date, u.full_name AS driver_name
        FROM documents doc
        JOIN drivers d ON d.id = doc.driver_id JOIN users u ON u.id = d.user_id
       WHERE doc.expiry_date IS NOT NULL AND doc.expiry_date <= CURRENT_DATE + INTERVAL '30 days'
       ORDER BY doc.expiry_date ASC`),
    db.query(`
      SELECT c.id, c.name, COUNT(j.id)::int AS jobs,
             COUNT(j.id) FILTER (WHERE j.status IN ('delivered','completed'))::int AS completed
        FROM companies c LEFT JOIN jobs j ON j.company_id = c.id
       WHERE c.status = 'approved'
       GROUP BY c.id ORDER BY jobs DESC`),
  ]);

  res.json({
    jobs_per_month: monthly.rows,
    top_drivers: topDrivers.rows,
    expiring_documents: expiring.rows,
    jobs_per_company: perCompany.rows,
  });
});

// GET /api/dashboard/search?q=  — search companies, drivers and jobs
router.get('/search', async (req, res) => {
  const q = `%${String(req.query.q || '').trim()}%`;
  if (q === '%%') return res.json({ companies: [], drivers: [], jobs: [] });

  const [companies, drivers, jobs] = await Promise.all([
    db.query(`SELECT id, name, status FROM companies WHERE name ILIKE $1 OR registration_number ILIKE $1 LIMIT 5`, [q]),
    db.query(`SELECT d.id, u.full_name, d.verification_status FROM drivers d JOIN users u ON u.id = d.user_id
               WHERE u.full_name ILIKE $1 OR u.email ILIKE $1 OR d.licence_number ILIKE $1 LIMIT 5`, [q]),
    db.query(`SELECT id, job_code, status, pickup_location, delivery_location FROM jobs
               WHERE job_code ILIKE $1 OR container_number ILIKE $1 OR pickup_location ILIKE $1
                  OR delivery_location ILIKE $1 LIMIT 5`, [q]),
  ]);
  res.json({ companies: companies.rows, drivers: drivers.rows, jobs: jobs.rows });
});

module.exports = router;
