import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { CheckCircle2, Circle, ClipboardList, Download, MapPin } from 'lucide-react';
import { useApi } from '../hooks/useApi';
import { downloadCsv, fmtDateTime, fmtLKR, label } from '../utils/format';
import { Card, Details, Empty, ErrorNote, Loading, PageHeader, Pager, SearchInput, Tabs } from '../components/common/Card';
import Badge from '../components/common/Badge';

const FILTERS = [['', 'All'], ['active', 'Active'], ['delayed', 'Delayed'], ['pending', 'Pending'], ['completed', 'Completed'], ['cancelled', 'Cancelled']];
const FLOW = ['pending', 'assigned', 'accepted', 'on_the_way', 'picked_up', 'delivered', 'completed'];

export default function Jobs() {
  const [params, setParams] = useSearchParams();
  const selectedId = params.get('id');
  const [filter, setFilter] = useState('');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const list = useApi(`/jobs?status=${filter}&search=${encodeURIComponent(search)}&page=${page}`);

  function exportCsv() {
    downloadCsv('transport-jobs.csv', list.data.data.map((j) => ({
      job: j.job_code, company: j.company_name, driver: j.driver_name, truck: j.truck_plate, from: j.pickup_location,
      to: j.delivery_location, pickup_time: j.pickup_time, status: j.status, price_lkr: j.price_lkr,
    })));
  }

  return (
    <>
      <PageHeader crumb="Management / Transport jobs" title="Transport jobs" subtitle="Monitor every job from pickup to delivery.">
        <SearchInput placeholder="Job ID, container or place" value={search} onChange={(v) => { setSearch(v); setPage(1); }} />
        <button className="btn btn-light" onClick={exportCsv} disabled={!list.data?.data.length}><Download size={16} /> Export</button>
      </PageHeader>
      <Tabs value={filter} onChange={(v) => { setFilter(v); setPage(1); }} options={FILTERS} />

      <div className="split">
        <Card flush>
          <ErrorNote error={list.error} />
          {!list.data ? <Loading /> : list.data.data.length === 0 ? <Empty text="No jobs found" icon={ClipboardList} /> : (
            <table className="selectable">
              <thead><tr><th>Job</th><th>Company</th><th>Driver</th><th>Route</th><th>Pickup</th><th>Status</th></tr></thead>
              <tbody>
                {list.data.data.map((j) => (
                  <tr key={j.id} className={String(j.id) === selectedId ? 'selected' : ''} onClick={() => setParams({ id: j.id })}>
                    <td className="nowrap"><strong>{j.job_code}</strong><small className="cell-sub">{j.container_size_ft} ft · {fmtLKR(j.price_lkr)}</small></td>
                    <td>{j.company_name}</td>
                    <td>{j.driver_name || <span className="muted">Not assigned</span>}</td>
                    <td>{j.pickup_location} → {j.delivery_location}</td>
                    <td className="nowrap">{fmtDateTime(j.pickup_time)}</td>
                    <td><Badge status={j.status} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
          {list.data && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
        </Card>

        {selectedId ? <JobPanel key={selectedId} id={selectedId} /> : <Card><Empty text="Select a job to monitor its progress" icon={MapPin} /></Card>}
      </div>
    </>
  );
}

function JobPanel({ id }) {
  const { data: j, error } = useApi(`/jobs/${id}`, { refreshMs: 20000 });
  if (error) return <Card><ErrorNote error={error} /></Card>;
  if (!j) return <Card><Loading /></Card>;

  const reached = new Set(j.events.map((e) => e.status));
  const eventFor = (s) => [...j.events].reverse().find((e) => e.status === s);

  return (
    <Card title={j.job_code} action={<Badge status={j.status} />} className="sticky">

      <Details items={[
        ['Company', j.company_name],
        ['Manager', j.manager_name],
        ['Driver', j.driver_name],
        ['Truck', j.truck_plate],
        ['Container', `${j.container_number || '—'} · ${j.container_size_ft} ft${j.load_weight_kg ? ` · ${j.load_weight_kg.toLocaleString()} kg` : ''}`],
        ['Route', `${j.pickup_location} → ${j.delivery_location}`],
        ['Pickup time', fmtDateTime(j.pickup_time)],
        ['Price', fmtLKR(j.price_lkr)],
        j.seal_number && ['Seal no.', j.seal_number],
        j.receiver_name && ['Received by', `${j.receiver_name} · ${fmtDateTime(j.delivered_at)}`],
      ]} />

      <h4 className="sub-title">Progress</h4>
      {j.status === 'cancelled' ? <p className="note danger">This job was cancelled.</p> : (
        <ol className="steps">
          {FLOW.map((s) => {
            const ev = eventFor(s);
            return (
              <li key={s} className={reached.has(s) ? 'done' : ''}>
                {reached.has(s) ? <CheckCircle2 size={18} /> : <Circle size={18} />}
                <div><strong>{label(s)}</strong>{ev && <small>{fmtDateTime(ev.created_at)}{ev.note ? ` · ${ev.note}` : ''}</small>}</div>
              </li>
            );
          })}
          {j.status === 'delayed' && <li className="warn"><Circle size={18} /><div><strong>Delayed</strong><small>{fmtDateTime(eventFor('delayed')?.created_at)}</small></div></li>}
        </ol>
      )}

      {j.incidents.length > 0 && (
        <>
          <h4 className="sub-title">Incidents</h4>
          <ul className="doc-list">
            {j.incidents.map((i) => <li key={i.id}><span>{label(i.type)} — {i.description || 'No description'}</span><Badge status={i.status} /></li>)}
          </ul>
        </>
      )}
    </Card>
  );
}
