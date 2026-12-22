// /api/notifications — the signed-in user's notifications (mobile app Alerts tab)
const router = require('express').Router();
const db = require('../config/db');
const { authenticate } = require('../middleware/auth');

router.use(authenticate);

// GET /api/notifications — latest 50, newest first, with the unread count
router.get('/', async (req, res) => {
  const { rows } = await db.query(
    `SELECT id, title, body, type, is_read, created_at FROM notifications
      WHERE user_id = $1 ORDER BY created_at DESC LIMIT 50`, [req.user.id]);
  res.json({ data: rows, unread: rows.filter((n) => !n.is_read).length });
});

// PATCH /api/notifications/read — mark all as read
router.patch('/read', async (req, res) => {
  await db.query('UPDATE notifications SET is_read = TRUE WHERE user_id = $1 AND is_read = FALSE', [req.user.id]);
  res.json({ ok: true });
});

module.exports = router;
