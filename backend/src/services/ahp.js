// AHP (Analytic Hierarchy Process) for the driver recommendation weights.
//
// The admin compares the criteria two at a time on Saaty's 1–9 scale
// ("distance is 3× as important as rating"). From those comparisons AHP finds
// one weight per criterion and checks that the comparisons do not contradict each other.
//
//  1. Build the n×n pairwise matrix A: A[i][j] = how much more important i is than j,
//     A[j][i] = 1 / A[i][j], and A[i][i] = 1.
//  2. Weights = the principal eigenvector of A (found by power iteration), scaled to sum to 1.
//  3. λmax = average of (A·w)[i] / w[i]
//     Consistency index  CI = (λmax − n) / (n − 1)
//     Consistency ratio  CR = CI / RI   (RI = random index for a matrix of size n)
//     CR ≤ 0.10 means the comparisons are consistent enough to use.

const CRITERIA = [
  { key: 'distance', label: 'Distance to pickup', description: 'How close the driver is to the pickup point' },
  { key: 'rating', label: 'Rating', description: 'Average rating from managers' },
  { key: 'on_time', label: 'On-time pickups', description: 'Share of pickups made within 15 minutes' },
  { key: 'experience', label: 'Experience', description: 'Years of driving and completed trips' },
  { key: 'safety', label: 'Safety', description: 'Few accidents, load issues and complaints' },
  { key: 'acceptance', label: 'Acceptance', description: 'Accepts the jobs that are sent' },
];

// Saaty's random index for n = 1…10
const RANDOM_INDEX = [0, 0, 0, 0.58, 0.9, 1.12, 1.24, 1.32, 1.41, 1.45, 1.49];
const MAX_CR = 0.1;

// Every pair once, in a fixed order: distance:rating, distance:on_time, …
const PAIRS = CRITERIA.flatMap((a, i) => CRITERIA.slice(i + 1).map((b) => `${a.key}:${b.key}`));

// Starting comparisons (value = how much more important the first criterion is than the second)
const DEFAULT_COMPARISONS = {
  'distance:rating': 2, 'distance:on_time': 2, 'distance:experience': 3, 'distance:safety': 3, 'distance:acceptance': 3,
  'rating:on_time': 1, 'rating:experience': 2, 'rating:safety': 2, 'rating:acceptance': 2,
  'on_time:experience': 2, 'on_time:safety': 2, 'on_time:acceptance': 2,
  'experience:safety': 1, 'experience:acceptance': 1,
  'safety:acceptance': 1,
};

// Allowed values: 1/9 … 1/2, 1, 2 … 9
const ALLOWED = [...[9, 8, 7, 6, 5, 4, 3, 2].map((n) => 1 / n), 1, 2, 3, 4, 5, 6, 7, 8, 9];
const isAllowed = (v) => ALLOWED.some((a) => Math.abs(a - v) < 1e-3);

// Throws a readable message if a comparison is missing or not on the 1–9 scale
function validate(comparisons) {
  if (!comparisons || typeof comparisons !== 'object') throw new Error('comparisons are required');
  for (const pair of PAIRS) {
    const v = Number(comparisons[pair]);
    if (!Number.isFinite(v) || !isAllowed(v)) {
      const [a, b] = pair.split(':').map((k) => CRITERIA.find((c) => c.key === k).label);
      throw new Error(`Comparison "${a} vs ${b}" must be on the 1–9 scale`);
    }
  }
}

function buildMatrix(comparisons) {
  const n = CRITERIA.length;
  const A = Array.from({ length: n }, () => Array(n).fill(1));
  CRITERIA.forEach((a, i) => CRITERIA.forEach((b, j) => {
    if (i < j) {
      const v = Number(comparisons[`${a.key}:${b.key}`]);
      A[i][j] = v;
      A[j][i] = 1 / v;
    }
  }));
  return A;
}

// Returns { weights: { distance: 0.31, … }, lambda_max, ci, cr, consistent }
function calculate(comparisons) {
  validate(comparisons);
  const A = buildMatrix(comparisons);
  const n = A.length;

  // Power iteration: w ← A·w, normalised, until it stops changing
  let w = Array(n).fill(1 / n);
  for (let iter = 0; iter < 100; iter += 1) {
    const next = A.map((row) => row.reduce((s, a, j) => s + a * w[j], 0));
    const sum = next.reduce((s, v) => s + v, 0);
    const normalised = next.map((v) => v / sum);
    const change = normalised.reduce((m, v, i) => Math.max(m, Math.abs(v - w[i])), 0);
    w = normalised;
    if (change < 1e-10) break;
  }

  const Aw = A.map((row) => row.reduce((s, a, j) => s + a * w[j], 0));
  const lambdaMax = Aw.reduce((s, v, i) => s + v / w[i], 0) / n;
  const ci = (lambdaMax - n) / (n - 1);
  const cr = RANDOM_INDEX[n] ? ci / RANDOM_INDEX[n] : 0;

  const round = (v, d = 4) => Math.round(v * 10 ** d) / 10 ** d;
  return {
    weights: Object.fromEntries(CRITERIA.map((c, i) => [c.key, round(w[i])])),
    lambda_max: round(lambdaMax),
    ci: round(Math.max(ci, 0)),
    cr: round(Math.max(cr, 0)),
    consistent: cr <= MAX_CR,
  };
}

module.exports = { CRITERIA, PAIRS, DEFAULT_COMPARISONS, MAX_CR, calculate, validate };
