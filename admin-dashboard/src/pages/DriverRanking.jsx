// Driver ranking: the admin compares the six recommendation criteria in pairs (AHP, Saaty 1–9 scale).
// The backend turns the comparisons into weights and a consistency ratio (CR); only CR ≤ 0.10 can be saved.
import { useEffect, useMemo, useState } from 'react';
import { CheckCircle2, RotateCcw, Scale, SlidersHorizontal, TriangleAlert } from 'lucide-react';
import { api } from '../api/client';
import { useApi } from '../hooks/useApi';
import { fmtDateTime } from '../utils/format';
import { Card, ErrorNote, Loading, PageHeader } from '../components/common/Card';
import { useToast } from '../components/common/Toast';

// Slider position −8…8 ↔ Saaty value. Left (negative) = the first criterion is more important.
const toValue = (pos) => (pos <= 0 ? 1 - pos : 1 / (1 + pos));
const toPos = (value) => (value >= 1 ? -(Math.round(value) - 1) : Math.round(1 / value) - 1);

const WORDS = { 1: 'equally important', 2: 'a little more important', 3: 'moderately more important',
  4: 'moderately to strongly more important', 5: 'strongly more important', 6: 'strongly to very strongly more important',
  7: 'very strongly more important', 8: 'very to extremely more important', 9: 'extremely more important' };

const same = (a, b) => a && b && Object.keys(a).every((k) => Math.abs(Number(a[k]) - Number(b[k])) < 1e-3);

export default function DriverRanking() {
  const settings = useApi('/recommendation-settings');
  const toast = useToast();
  const [comparisons, setComparisons] = useState(null);
  const [result, setResult] = useState(null);
  const [error, setError] = useState(null);
  const [saving, setSaving] = useState(false);

  const s = settings.data;
  const label = useMemo(() => Object.fromEntries((s?.criteria || []).map((c) => [c.key, c.label])), [s]);

  useEffect(() => {
    if (s && !comparisons) setComparisons(s.comparisons);
  }, [s, comparisons]);

  // Recalculate the weights on the server a moment after each change
  useEffect(() => {
    if (!comparisons) return undefined;
    const timer = setTimeout(() => {
      api('/recommendation-settings/preview', { method: 'POST', body: { comparisons } })
        .then((r) => { setResult(r); setError(null); })
        .catch((e) => setError(e.message));
    }, 200);
    return () => clearTimeout(timer);
  }, [comparisons]);

  if (settings.loading && !s) return <Loading />;
  if (settings.error) return <ErrorNote error={settings.error} />;
  if (!comparisons) return <Loading />;

  const changed = !same(comparisons, s.comparisons);
  const isDefault = same(comparisons, s.default_comparisons);
  const set = (pair, pos) => setComparisons({ ...comparisons, [pair]: toValue(pos) });

  async function save() {
    setSaving(true);
    try {
      await api('/recommendation-settings', { method: 'PUT', body: { comparisons } });
      toast('Driver ranking weights saved');
      settings.reload();
    } catch (e) {
      setError(e.message);
    }
    setSaving(false);
  }

  return (
    <>
      <PageHeader
        crumb="System / Driver ranking"
        title="Driver ranking"
        subtitle="Decide what matters most when the app recommends a driver for a job. Compare the criteria two at a time."
      />
      <div className="split">
        <Card title="Compare the criteria" icon={Scale}>
          <p className="muted ahp-help">
            Move each slider towards the criterion that matters more, and how much more (1 = equal, 9 = extremely
            more important).
          </p>
          <div className="ahp-list">
            {s.pairs.map((pair) => {
              const [a, b] = pair.split(':');
              const value = Number(comparisons[pair]);
              const pos = toPos(value);
              const strength = value >= 1 ? Math.round(value) : Math.round(1 / value);
              const winner = value >= 1 ? a : b;
              return (
                <div key={pair} className="ahp-row">
                  <span className={pos < 0 ? 'ahp-name strong' : 'ahp-name'}>{label[a]}</span>
                  <div className="ahp-slider">
                    <input
                      type="range"
                      min={-8}
                      max={8}
                      step={1}
                      value={pos}
                      onChange={(e) => set(pair, Number(e.target.value))}
                      aria-label={`${label[a]} compared with ${label[b]}`}
                      aria-valuetext={strength === 1 ? 'Equally important' : `${label[winner]} ${strength} times`}
                    />
                    <span className="ahp-caption">
                      {strength === 1 ? 'Equally important' : <><b>{label[winner]}</b> is {WORDS[strength]} ({strength}×)</>}
                    </span>
                  </div>
                  <span className={pos > 0 ? 'ahp-name right strong' : 'ahp-name right'}>{label[b]}</span>
                </div>
              );
            })}
          </div>
        </Card>

        <div className="ahp-side">
          <Card title="Resulting weights" icon={SlidersHorizontal}>
            {!result ? <Loading /> : (
              <>
                <ul className="weights">
                  {s.criteria.map((c) => {
                    const w = result.weights[c.key];
                    return (
                      <li key={c.key}>
                        <div className="weight-top">
                          <span>{c.label}</span>
                          <b>{Math.round(w * 100)}%</b>
                        </div>
                        <div className="weight-bar"><span style={{ width: `${w * 100}%` }} /></div>
                        <small className="muted">{c.description}</small>
                      </li>
                    );
                  })}
                </ul>
                <div className={result.consistent ? 'cr-box ok' : 'cr-box bad'}>
                  {result.consistent ? <CheckCircle2 size={18} /> : <TriangleAlert size={18} />}
                  <div>
                    <b>Consistency ratio {result.cr.toFixed(3)}</b>
                    <span>
                      {result.consistent
                        ? 'The comparisons agree with each other (must be 0.10 or lower).'
                        : 'Some comparisons contradict each other. For example, if A > B and B > C, A should not be less than C. Adjust the sliders until this is 0.10 or lower.'}
                    </span>
                  </div>
                </div>
              </>
            )}
            <ErrorNote error={error} />
            <div className="ahp-actions">
              <button className="btn btn-primary" disabled={!changed || !result?.consistent || saving} onClick={save}>
                {saving ? 'Saving…' : 'Save weights'}
              </button>
              {changed && <button className="btn btn-light" onClick={() => setComparisons(s.comparisons)}>Undo changes</button>}
              {!isDefault && (
                <button className="btn btn-light" onClick={() => setComparisons(s.default_comparisons)}>
                  <RotateCcw size={15} /> Defaults
                </button>
              )}
            </div>
            <p className="muted small">
              {s.is_default ? 'Using the default weights.' : `Last saved by ${s.updated_by_name || 'an admin'} · ${fmtDateTime(s.updated_at)}`}
            </p>
          </Card>

          <Card title="How it works">
            <ol className="ahp-steps muted">
              <li>Drivers who cannot take the job are left out: not verified, not available, on another trip, licence class too low or an expired document.</li>
              <li>Every other driver gets a value from 0 to 1 for each criterion. New drivers start from a fair middle value.</li>
              <li>Score = Σ weight × value, shown to the manager as 0–100 with the driver&apos;s strengths and concerns.</li>
            </ol>
          </Card>
        </div>
      </div>
    </>
  );
}
