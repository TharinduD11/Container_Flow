// /api/documents — upload and view driver / company / pickup documents
const router = require('express').Router();
const path = require('path');
const db = require('../config/db');
const upload = require('../middleware/upload');
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit } = require('../utils/helpers');

const DRIVER_TYPES = ['driving_licence', 'port_entry_pass', 'experience_record', 'nic', 'truck_document', 'pickup_document', 'other'];
const COMPANY_TYPES = ['company_registration', 'tax_document', 'other'];

router.use(authenticate);

// POST /api/documents  (multipart: file, type, expiry_date?, job_id?)
// Drivers upload their own documents; managers upload company documents.
router.post('/', authorize('driver', 'manager'), upload.single('file'), async (req, res) => {
  if (!req.file) throw new ApiError(400, 'file is required');
  const { type, expiry_date, job_id } = req.body;
  const isDriver = req.user.role === 'driver';
  if (!(isDriver ? DRIVER_TYPES : COMPANY_TYPES).includes(type)) throw new ApiError(400, 'Invalid document type');

  const { rows } = await db.query(
    `INSERT INTO documents (driver_id, company_id, job_id, type, file_path, original_name, expiry_date)
     VALUES ($1, $2, $3, $4, $5, $6, $7)
     RETURNING id, type, original_name, expiry_date, status, uploaded_at`,
    [isDriver ? req.user.driver_id : null, isDriver ? null : req.user.company_id, job_id || null,
     type, req.file.filename, req.file.originalname, expiry_date || null]
  );
  await audit(req.user.id, 'Uploaded document', 'document', rows[0].id, type);
  res.status(201).json(rows[0]);
});

// GET /api/documents/:id/file — download (admin, owner driver, or own company manager)
router.get('/:id/file', async (req, res) => {
  const { rows } = await db.query(
    `SELECT doc.*, d.company_id AS driver_company_id
       FROM documents doc LEFT JOIN drivers d ON d.id = doc.driver_id WHERE doc.id = $1`, [req.params.id]);
  const doc = rows[0];
  if (!doc) throw new ApiError(404, 'Document not found');

  const u = req.user;
  const allowed = u.role === 'admin'
    || (u.role === 'driver' && doc.driver_id === u.driver_id)
    || (u.role === 'manager' && (doc.company_id === u.company_id || doc.driver_company_id === u.company_id));
  if (!allowed) throw new ApiError(403, 'Not allowed');

  res.sendFile(path.join(__dirname, '..', '..', 'uploads', path.basename(doc.file_path)), {
    headers: { 'Content-Disposition': `inline; filename="${doc.original_name || 'document'}"` },
  });
});

// PATCH /api/documents/:id/status (admin)  body: { status: accepted|rejected|to_review }
router.patch('/:id/status', authorize('admin'), async (req, res) => {
  const { status } = req.body || {};
  if (!['accepted', 'rejected', 'to_review'].includes(status)) throw new ApiError(400, 'Invalid status');
  const { rows } = await db.query(
    `UPDATE documents SET status = $1, reviewed_by = $2, reviewed_at = NOW() WHERE id = $3
     RETURNING id, type, status`, [status, req.user.id, req.params.id]);
  if (!rows.length) throw new ApiError(404, 'Document not found');
  await audit(req.user.id, `Marked document ${status.replace('_', ' ')}`, 'document', rows[0].id, rows[0].type);
  res.json(rows[0]);
});

module.exports = router;
