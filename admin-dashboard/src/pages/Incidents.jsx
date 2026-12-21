import { useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertOctagon, Clock, MessageSquare, Package, ShieldCheck, Wrench } from 'lucide-react';
import { api } from '../api/client';
import { useApi } from '../hooks/useApi';
import { label, timeAgo, fmtDateTime } from '../utils/format';
import { Empty, ErrorNote, Loading, PageHeader, Pager, Tabs } from '../components/common/Card';
import Badge from '../components/common/Badge';
import { useToast } from '../components/common/Toast';

const FILTERS = [['open', 'Open'], ['resolved', 'Resolved'], ['', 'All']];
const ICON = { accident: AlertOctagon, breakdown: Wrench, delay: Clock, load_issue: Package, complaint: MessageSquare, other: MessageSquare };
const URGENT = ['accident', 'breakdown'];

export default function Incidents() {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const [page, setPage] = useState(1);
  const list = useApi(`/incidents?status=${filter}&page=${page}`, { refreshMs: 20000 });

  async function setStatus(i, status) {
    try {
      await api(`/incidents/${i.id}/status`, { method: 'PATCH', body: { status } });
      toast(status === 'resolved' ? 'Incident resolved' : 'Incident acknowledged');
      list.reload();
    } catch (e) {
      toast(e.message, 'error');
    }
  }

  return (
    <>
      <PageHeader crumb="Monitoring / Incidents" title="Incidents"
        subtitle="Accident, breakdown and delay reports sent by drivers. Refreshes automatically." />
      <Tabs value={filter} onChange={(v) => { setFilter(v); setPage(1); }} options={FILTERS} />
      <ErrorNote error={list.error} />

      {!list.data ? <Loading /> : list.data.data.length === 0 ? <div className="card"><Empty text="No incidents here" icon={ShieldCheck} /></div> : (
        <div className="incident-grid">
          {list.data.data.map((i) => {
            const Icon = ICON[i.type] || MessageSquare;
            const urgent = URGENT.includes(i.type) && i.status !== 'resolved';
            return (
              <article key={i.id} className={`incident ${urgent ? 'urgent' : ''}`}>
                <div className="incident-head">
                  <span className={`stat-icon tone-${urgent ? 'red' : i.type === 'delay' ? 'amber' : 'blue'}`}><Icon size={20} /></span>
                  <div>
                    <strong>{label(i.type)}</strong>
                    <small className="muted">{timeAgo(i.created_at)} · {fmtDateTime(i.created_at)}</small>
                  </div>
                  <Badge status={i.status} />
                </div>
                <p>{i.description || 'No description given.'}</p>
                <div className="incident-meta">
                  <span>Reported by <strong>{i.reported_by_name}</strong></span>
                  {i.job_id && <span>Job <Link to={`/jobs?id=${i.job_id}`}>{i.job_code}</Link> · {i.company_name}</span>}
                  {i.latitude && <a href={`https://www.google.com/maps?q=${i.latitude},${i.longitude}`} target="_blank" rel="noreferrer">View location</a>}
                </div>
                {i.status !== 'resolved' && (
                  <div className="incident-actions">
                    {i.status === 'open' && <button className="btn btn-light btn-sm" onClick={() => setStatus(i, 'in_progress')}>Acknowledge</button>}
                    <button className="btn btn-primary btn-sm" onClick={() => setStatus(i, 'resolved')}>Mark resolved</button>
                  </div>
                )}
              </article>
            );
          })}
        </div>
      )}
      {list.data && list.data.total > list.data.limit && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
      <p className="muted small">Alerts help managers react quickly. Drivers are reminded to call emergency services (119 / 1990) in a real emergency.</p>
    </>
  );
}
