// Stored AHP comparisons and weights for the driver recommendation.
// Until the admin saves their own comparisons, the defaults in ahp.js are used.
const db = require('../config/db');
const ahp = require('./ahp');

async function getSettings() {
  const { rows } = await db.query(
    `SELECT s.comparisons, s.weights, s.consistency_ratio, s.updated_at, u.full_name AS updated_by_name
       FROM recommendation_settings s LEFT JOIN users u ON u.id = s.updated_by WHERE s.id = 1`);
  if (rows.length) {
    const r = rows[0];
    return { ...r, consistency_ratio: Number(r.consistency_ratio), is_default: false };
  }
  const result = ahp.calculate(ahp.DEFAULT_COMPARISONS);
  return {
    comparisons: ahp.DEFAULT_COMPARISONS,
    weights: result.weights,
    consistency_ratio: result.cr,
    updated_at: null,
    updated_by_name: null,
    is_default: true,
  };
}

async function saveSettings(comparisons, weights, cr, userId) {
  await db.query(
    `INSERT INTO recommendation_settings (id, comparisons, weights, consistency_ratio, updated_by, updated_at)
     VALUES (1, $1, $2, $3, $4, NOW())
     ON CONFLICT (id) DO UPDATE SET comparisons = $1, weights = $2, consistency_ratio = $3, updated_by = $4, updated_at = NOW()`,
    [JSON.stringify(comparisons), JSON.stringify(weights), cr, userId]);
}

module.exports = { getSettings, saveSettings };
