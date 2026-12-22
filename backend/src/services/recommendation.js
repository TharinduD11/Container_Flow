// Driver recommendation for a job.
//
// Step 1 – filter: only drivers who can legally and practically take the job
//          (verified, available, not on a trip, licence class high enough, no expired documents).
// Step 2 – score: each remaining driver gets a 0–1 value for six criteria.
// Step 3 – rank: score = Σ weight × value, shown to the manager as 0–100.
//
// The weights come from the admin's AHP pairwise comparisons (see ahp.js and settings.js).
const db = require('../config/db');
const { getSettings } = require('./settings');

// Licence classes from lowest to highest
const LICENCE_RANK = { B: 1, C1: 2, C: 3, CE: 4 };

const MAX_DISTANCE_KM = 60;  // at or beyond this the distance value is 0
const LATE_MINUTES = 15;     // a pickup this late still counts as on time
const PRIOR_WEIGHT = 3;      // how many "imaginary" past jobs a new driver starts with (see smooth)

// A driver with little history should not get 100% or 0% from one job.
// smooth() mixes the real result with a neutral starting value:
//   (successes + prior × k) / (attempts + k)
// so a new driver starts at the prior and moves towards their real record as jobs add up.
function smooth(successes, attempts, prior) {
  return (successes + prior * PRIOR_WEIGHT) / (attempts + PRIOR_WEIGHT);
}

function distanceKm(lat1, lng1, lat2, lng2) {
  if ([lat1, lng1, lat2, lng2].some((v) => v === null || v === undefined)) return null;
  const rad = (v) => (Number(v) * Math.PI) / 180;
  const a = Math.sin((rad(lat2) - rad(lat1)) / 2) ** 2
    + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin((rad(lng2) - rad(lng1)) / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(a)); // haversine, straight-line km
}

// Truck's licence class if a truck is chosen; otherwise by container size
// (assumption: 20 ft needs a heavy vehicle licence C, 40/45 ft need CE).
function requiredLicence(job, truck) {
  if (truck?.required_licence_class) return truck.required_licence_class;
  return Number(job.container_size_ft) <= 20 ? 'C' : 'CE';
}

const round = (n, d = 2) => Math.round(n * 10 ** d) / 10 ** d;

async function recommendDrivers(job, user, truckId) {
  const { weights: WEIGHTS } = await getSettings();
  let truck = null;
  if (truckId) {
    const t = await db.query('SELECT * FROM trucks WHERE id = $1 AND company_id = $2', [truckId, user.company_id]);
    truck = t.rows[0] || null;
  }
  const licence = requiredLicence(job, truck);

  // Own company drivers + approved independent drivers, with the history each criterion needs
  const { rows } = await db.query(
    `SELECT d.id, d.licence_class, d.experience_years, d.is_available, d.last_latitude, d.last_longitude,
            u.id AS user_id, u.full_name, u.phone, u.photo_updated_at, c.name AS company_name,
            (SELECT COUNT(*) FROM ratings r WHERE r.driver_id = d.id)::int AS rating_count,
            (SELECT COALESCE(SUM(score), 0) FROM ratings r WHERE r.driver_id = d.id)::float AS rating_sum,
            (SELECT COUNT(*) FROM jobs j WHERE j.driver_id = d.id AND j.status IN ('delivered','completed'))::int AS trips,
            (SELECT COUNT(*) FROM jobs j WHERE j.driver_id = d.id AND j.picked_up_at IS NOT NULL)::int AS pickups,
            (SELECT COUNT(*) FROM jobs j WHERE j.driver_id = d.id AND j.picked_up_at IS NOT NULL
                AND j.picked_up_at <= j.pickup_time + make_interval(mins => $2))::int AS on_time_pickups,
            (SELECT COUNT(*) FROM incidents i JOIN jobs j ON j.id = i.job_id
              WHERE j.driver_id = d.id AND i.type IN ('accident','load_issue','complaint'))::int AS bad_incidents,
            (SELECT COUNT(*) FROM job_events e WHERE e.created_by = u.id AND e.status = 'accepted')::int AS accepted,
            (SELECT COUNT(*) FROM job_events e WHERE e.created_by = u.id AND e.note = 'Driver declined')::int AS declined,
            EXISTS (SELECT 1 FROM jobs j WHERE j.driver_id = d.id
                      AND j.status IN ('accepted','on_the_way','picked_up','delayed')) AS on_trip,
            EXISTS (SELECT 1 FROM documents x WHERE x.driver_id = d.id AND x.expiry_date < CURRENT_DATE) AS has_expired
       FROM drivers d
       JOIN users u ON u.id = d.user_id
       LEFT JOIN companies c ON c.id = d.company_id
      WHERE d.verification_status = 'approved' AND u.is_active
        AND (d.company_id = $1 OR d.company_id IS NULL)`,
    [user.company_id, LATE_MINUTES]);

  const recommended = [];
  const notEligible = [];

  for (const d of rows) {
    // ---------- Step 1: filter ----------
    let reason = null;
    if (!d.is_available) reason = 'Not available (off duty)';
    else if (d.on_trip) reason = 'On another trip';
    else if ((LICENCE_RANK[d.licence_class] || 0) < LICENCE_RANK[licence]) reason = `Needs licence ${licence}, has ${d.licence_class || 'none'}`;
    else if (d.has_expired) reason = 'Has an expired document';
    if (reason) {
      notEligible.push({ id: d.id, full_name: d.full_name, reason });
      continue;
    }

    // ---------- Step 2: score each criterion 0–1 ----------
    const km = distanceKm(d.last_latitude, d.last_longitude, job.pickup_latitude, job.pickup_longitude);
    const years = Number(d.experience_years) || 0;
    const avgRating = d.rating_count ? d.rating_sum / d.rating_count : null;
    const onTimeRate = d.pickups ? d.on_time_pickups / d.pickups : null;
    const decisions = d.accepted + d.declined;

    const values = {
      distance: km === null ? 0.5 : Math.max(0, 1 - km / MAX_DISTANCE_KM),
      rating: smooth(d.rating_sum / 5, d.rating_count, 0.7), // a new driver counts as 3.5 stars
      on_time: smooth(d.on_time_pickups, d.pickups, 0.7),
      experience: 0.7 * Math.min(years, 10) / 10 + 0.3 * Math.min(d.trips, 30) / 30, // full marks at 10 yrs and 30 trips
      safety: Math.max(0, 1 - (2 * d.bad_incidents) / (d.trips + PRIOR_WEIGHT)),
      acceptance: smooth(d.accepted, decisions, 0.8),
    };

    // ---------- Step 3: weighted score ----------
    const score = Object.keys(WEIGHTS).reduce((sum, k) => sum + WEIGHTS[k] * values[k], 0);

    // Plain-language reasons, only for criteria the driver has real history for:
    // strengths = the strong criteria that added the most, concerns = the weak ones.
    const known = {
      distance: km !== null,
      rating: d.rating_count > 0,
      on_time: d.pickups > 0,
      experience: true,
      safety: d.trips > 0 || d.bad_incidents > 0,
      acceptance: decisions > 0,
    };
    const text = {
      distance: `${km !== null && km < 10 ? km.toFixed(1) : Math.round(km ?? 0)} km from pickup`,
      rating: `★${(avgRating ?? 0).toFixed(1)} from ${d.rating_count} rating${d.rating_count === 1 ? '' : 's'}`,
      on_time: `${Math.round((onTimeRate ?? 0) * 100)}% on-time pickups`,
      experience: `${years} yrs · ${d.trips} trips`,
      safety: d.bad_incidents ? `${d.bad_incidents} incident${d.bad_incidents > 1 ? 's' : ''} on record` : 'No incidents on record',
      acceptance: `Accepts ${decisions ? Math.round((d.accepted / decisions) * 100) : 0}% of jobs`,
    };
    const keys = Object.keys(WEIGHTS).filter((k) => known[k]);
    const strengths = keys
      .filter((k) => values[k] >= 0.65)
      .sort((a, b) => WEIGHTS[b] * values[b] - WEIGHTS[a] * values[a])
      .slice(0, 3)
      .map((k) => text[k]);
    const concerns = keys
      .filter((k) => values[k] < 0.5)
      .sort((a, b) => WEIGHTS[b] * (1 - values[b]) - WEIGHTS[a] * (1 - values[a]))
      .slice(0, 2)
      .map((k) => text[k]);
    if (km === null) concerns.push('Location not known yet');

    recommended.push({
      id: d.id,
      user_id: d.user_id,
      photo_updated_at: d.photo_updated_at,
      full_name: d.full_name,
      phone: d.phone,
      company_name: d.company_name,
      licence_class: d.licence_class,
      experience_years: years,
      avg_rating: avgRating === null ? 0 : round(avgRating, 1),
      completed_trips: d.trips,
      distance_km: km === null ? null : round(km, 1),
      is_new: d.trips === 0 && d.rating_count === 0,
      score: Math.round(score * 100),
      criteria: Object.fromEntries(Object.keys(WEIGHTS).map((k) => [k, { value: round(values[k]), known: known[k], text: text[k] }])),
      strengths,
      concerns,
    });
  }

  recommended.sort((a, b) => b.score - a.score || (a.distance_km ?? 1e9) - (b.distance_km ?? 1e9));
  return { required_licence: licence, weights: WEIGHTS, data: recommended, not_eligible: notEligible };
}

module.exports = { recommendDrivers };
