// /api/recommendation-settings — AHP weights used to rank drivers for a job
const router = require('express').Router();
const { authenticate, authorize } = require('../middleware/auth');
const { ApiError, audit } = require('../utils/helpers');
const ahp = require('../services/ahp');
const { getSettings, saveSettings } = require('../services/settings');

router.use(authenticate);

// Keep only the 15 pairs, as numbers
const clean = (comparisons) => Object.fromEntries(ahp.PAIRS.map((p) => [p, Number(comparisons?.[p])]));

function check(comparisons) {
  try {
    return ahp.calculate(comparisons);
  } catch (err) {
    throw new ApiError(400, err.message);
  }
}

// GET /api/recommendation-settings (admin, manager) — current comparisons, weights and consistency
router.get('/', authorize('admin', 'manager'), async (req, res) => {
  const settings = await getSettings();
  res.json({
    ...settings,
    criteria: ahp.CRITERIA,
    pairs: ahp.PAIRS,
    default_comparisons: ahp.DEFAULT_COMPARISONS,
    max_cr: ahp.MAX_CR,
  });
});

// POST /api/recommendation-settings/preview (admin)  body: { comparisons }
// Calculates the weights and consistency ratio without saving
router.post('/preview', authorize('admin'), async (req, res) => {
  res.json(check(clean(req.body?.comparisons)));
});

// PUT /api/recommendation-settings (admin)  body: { comparisons }
// Saves only when the consistency ratio is 0.10 or lower
router.put('/', authorize('admin'), async (req, res) => {
  const comparisons = clean(req.body?.comparisons);
  const result = check(comparisons);
  if (!result.consistent) {
    throw new ApiError(400, `The comparisons contradict each other (CR ${result.cr.toFixed(2)}, must be 0.10 or lower)`);
  }
  await saveSettings(comparisons, result.weights, result.cr, req.user.id);
  await audit(req.user.id, 'Updated driver ranking weights', 'settings', 1, 'Driver recommendation',
    Object.fromEntries(Object.entries(result.weights).map(([k, v]) => [k, `${Math.round(v * 100)}%`])));
  res.json({ ...(await getSettings()), ...result });
});

module.exports = router;
