// JWT authentication + role-based access control
const jwt = require('jsonwebtoken');
const db = require('../config/db');
const { ApiError } = require('../utils/helpers');

// Requires a valid "Authorization: Bearer <token>" header.
async function authenticate(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) throw new ApiError(401, 'Authentication token missing');

  let payload;
  try {
    payload = jwt.verify(token, process.env.JWT_SECRET);
  } catch {
    throw new ApiError(401, 'Invalid or expired token');
  }

  const { rows } = await db.query(
    `SELECT u.id, u.full_name, u.email, u.role, u.company_id, u.is_active, d.id AS driver_id
       FROM users u LEFT JOIN drivers d ON d.user_id = u.id
      WHERE u.id = $1`,
    [payload.id]
  );
  const user = rows[0];
  if (!user || !user.is_active) throw new ApiError(401, 'Account not found or disabled');

  req.user = user;
  next();
}

// Allows only the listed roles, e.g. authorize('admin') or authorize('admin', 'manager').
function authorize(...roles) {
  return (req, res, next) => {
    if (!roles.includes(req.user.role)) {
      throw new ApiError(403, 'You do not have permission for this action');
    }
    next();
  };
}

module.exports = { authenticate, authorize };
