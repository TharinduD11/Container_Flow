const db = require('../config/db');

// Error with an HTTP status code; the error handler sends it to the client.
class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

// Record an action in the audit log (never blocks the request if it fails).
async function audit(userId, action, targetType, targetId, targetLabel, details) {
  try {
    await db.query(
      `INSERT INTO audit_log (user_id, action, target_type, target_id, target_label, details)
       VALUES ($1, $2, $3, $4, $5, $6)`,
      [userId, action, targetType, targetId, targetLabel, details ? JSON.stringify(details) : null]
    );
  } catch (err) {
    console.error('Audit log failed:', err.message);
  }
}

// Create an in-app notification (push delivery via FCM is added with the mobile app).
async function notify(userId, title, body, type = 'general') {
  await db.query(
    'INSERT INTO notifications (user_id, title, body, type) VALUES ($1, $2, $3, $4)',
    [userId, title, body, type]
  );
}

// Read ?page=&limit= safely.
function paging(query) {
  const limit = Math.min(Math.max(parseInt(query.limit, 10) || 20, 1), 100);
  const page = Math.max(parseInt(query.page, 10) || 1, 1);
  return { limit, offset: (page - 1) * limit, page };
}

module.exports = { ApiError, audit, notify, paging };
