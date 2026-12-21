import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { FileText, Star, UserCheck } from 'lucide-react';
import { api, openDocument } from '../api/client';
import { useApi } from '../hooks/useApi';
import { fmtDate, initials, label } from '../utils/format';
import { Card, Details, Empty, ErrorNote, Loading, PageHeader, Pager, SearchInput, Tabs } from '../components/common/Card';
import Badge from '../components/common/Badge';
import ReviewActions from '../components/common/ReviewActions';
import { useToast } from '../components/common/Toast';

const QUEUE = 'pending,under_review,info_requested';
const FILTERS = [[QUEUE, 'Pending applications'], ['approved', 'Verified'], ['rejected', 'Rejected'], ['', 'All drivers']];

export default function Drivers() {
  const [params, setParams] = useSearchParams();
  const selectedId = params.get('id');
  const [filter, setFilter] = useState(selectedId ? '' : QUEUE);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const list = useApi(`/drivers?status=${filter}&search=${encodeURIComponent(search)}&page=${page}`);

  return (
    <>
      <PageHeader crumb="Management / Driver verification" title="Driver verification"
        subtitle="Only approved drivers with valid documents can accept transport jobs.">
        <SearchInput placeholder="Search drivers" value={search} onChange={(v) => { setSearch(v); setPage(1); }} />
      </PageHeader>
      <Tabs value={filter} onChange={(v) => { setFilter(v); setPage(1); }} options={FILTERS} />

      <div className="split">
        <Card flush>
          <ErrorNote error={list.error} />
          {!list.data ? <Loading /> : list.data.data.length === 0 ? <Empty text="No drivers in this list" icon={UserCheck} /> : (
            <table className="selectable">
              <thead><tr><th>Applicant</th><th>Company</th><th>Licence</th><th>Experience</th><th>Rating</th><th>Status</th></tr></thead>
              <tbody>
                {list.data.data.map((d) => (
                  <tr key={d.id} className={String(d.id) === selectedId ? 'selected' : ''} onClick={() => setParams({ id: d.id })}>
                    <td>
                      <div className="person"><span className="avatar sm">{initials(d.full_name)}</span>
                        <div><strong>{d.full_name}</strong><small className="cell-sub">Applied {fmtDate(d.created_at)}</small></div>
                      </div>
                    </td>
                    <td>{d.company_name || <span className="muted">Independent</span>}</td>
                    <td>{d.licence_class || '—'}</td>
                    <td>{d.experience_years} yrs</td>
                    <td>{d.avg_rating ? <span className="rating"><Star size={14} /> {d.avg_rating}</span> : '—'}</td>
                    <td><Badge status={d.verification_status} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
          {list.data && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
        </Card>

        {selectedId
          ? <DriverPanel key={selectedId} id={selectedId} onChanged={list.reload} />
          : <Card><Empty text="Select a driver to see the application" icon={FileText} /></Card>}
      </div>
    </>
  );
}

function DriverPanel({ id, onChanged }) {
  const toast = useToast();
  const { data: d, error, reload } = useApi(`/drivers/${id}`);

  async function setStatus(status, note) {
    await api(`/drivers/${id}/verification`, { method: 'PATCH', body: { status, note } });
    toast({ approved: 'Driver approved', rejected: 'Driver rejected', info_requested: 'Information requested' }[status]);
    reload();
    onChanged();
  }

  if (error) return <Card><ErrorNote error={error} /></Card>;
  if (!d) return <Card><Loading /></Card>;
  const hasExpired = d.documents.some((doc) => doc.expired);

  return (
    <Card title="Application details" action={<Badge status={d.verification_status} />} className="sticky">
      <div className="person lg">
        <span className="avatar">{initials(d.full_name)}</span>
        <div>
          <h3 className="panel-name">{d.full_name}</h3>
          <small className="muted">{d.company_name || 'Independent driver'}</small>
        </div>
      </div>
      {d.verification_status === 'approved' && (
        <div className="mini-stats">
          <div><strong><Star size={14} /> {d.avg_rating || '—'}</strong><small>Rating</small></div>
          <div><strong>{d.completed_trips}</strong><small>Trips</small></div>
          <div><strong>{d.on_trip ? 'On trip' : d.is_available ? 'Available' : 'Offline'}</strong><small>Now</small></div>
        </div>
      )}
      <Details items={[
        ['Email', d.email],
        ['Phone', d.phone],
        ['NIC', d.nic_number],
        ['Licence', `${d.licence_number || '—'} (class ${d.licence_class || '—'})`],
        ['Experience', `${d.experience_years} years`],
      ]} />

      <h4 className="sub-title">Documents</h4>
      {hasExpired && <p className="note danger">This driver has an expired document and cannot be assigned jobs.</p>}
      {d.documents.length === 0 ? <p className="muted">No documents uploaded</p> : (
        <ul className="doc-list">
          {d.documents.map((doc) => (
            <li key={doc.id}>
              <div>
                <button className="doc-link" onClick={() => openDocument(doc.id).catch((e) => toast(e.message, 'error'))}>
                  <FileText size={16} /> {label(doc.type)}
                </button>
                {doc.expiry_date && <small className={doc.expired ? 'text-red' : 'muted'}>Expires {fmtDate(doc.expiry_date)}</small>}
              </div>
              <Badge status={doc.expired ? 'expired' : doc.status} />
            </li>
          ))}
        </ul>
      )}

      {d.ratings.length > 0 && (
        <>
          <h4 className="sub-title">Recent ratings</h4>
          <ul className="doc-list">
            {d.ratings.slice(0, 3).map((r, i) => (
              <li key={i}><span>{r.job_code}{r.comment ? ` — “${r.comment}”` : ''}</span><span className="rating"><Star size={14} /> {r.score}</span></li>
            ))}
          </ul>
        </>
      )}

      {d.verification_note && d.verification_status !== 'approved' && <p className="note">Last note: {d.verification_note}</p>}
      <ReviewActions name={d.full_name} kind="driver" status={d.verification_status} onSetStatus={setStatus} />
    </Card>
  );
}
