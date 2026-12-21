import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { Building2, FileText } from 'lucide-react';
import { api, openDocument } from '../api/client';
import { useApi } from '../hooks/useApi';
import { fmtDate, label } from '../utils/format';
import { Card, Details, Empty, ErrorNote, Loading, PageHeader, Pager, SearchInput, Tabs } from '../components/common/Card';
import Badge from '../components/common/Badge';
import ReviewActions from '../components/common/ReviewActions';
import { useToast } from '../components/common/Toast';

const QUEUE = 'pending,under_review,info_requested';
const FILTERS = [[QUEUE, 'Awaiting review'], ['approved', 'Approved'], ['rejected', 'Rejected'], ['', 'All']];

export default function Companies() {
  const [params, setParams] = useSearchParams();
  const selectedId = params.get('id');
  const [filter, setFilter] = useState(selectedId ? '' : QUEUE);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const list = useApi(`/companies?status=${filter}&search=${encodeURIComponent(search)}&page=${page}`);

  return (
    <>
      <PageHeader crumb="Management / Companies" title="Company applications" subtitle="Review transport companies before their managers can create jobs.">
        <SearchInput placeholder="Search companies" value={search} onChange={(v) => { setSearch(v); setPage(1); }} />
      </PageHeader>
      <Tabs value={filter} onChange={(v) => { setFilter(v); setPage(1); }} options={FILTERS} />

      <div className="split">
        <Card flush>
          <ErrorNote error={list.error} />
          {!list.data ? <Loading /> : list.data.data.length === 0 ? <Empty text="No companies in this list" icon={Building2} /> : (
            <table className="selectable">
              <thead><tr><th>Company</th><th>Registration no.</th><th>Submitted</th><th>Drivers</th><th>Trucks</th><th>Status</th></tr></thead>
              <tbody>
                {list.data.data.map((c) => (
                  <tr key={c.id} className={String(c.id) === selectedId ? 'selected' : ''} onClick={() => setParams({ id: c.id })}>
                    <td><strong>{c.name}</strong><small className="cell-sub">{c.address}</small></td>
                    <td>{c.registration_number || '—'}</td>
                    <td>{fmtDate(c.created_at)}</td>
                    <td>{c.driver_count}</td>
                    <td>{c.truck_count}</td>
                    <td><Badge status={c.status} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
          {list.data && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
        </Card>

        {selectedId
          ? <CompanyPanel key={selectedId} id={selectedId} onChanged={list.reload} />
          : <Card><Empty text="Select a company to review its documents" icon={FileText} /></Card>}
      </div>
    </>
  );
}

function CompanyPanel({ id, onChanged }) {
  const toast = useToast();
  const { data: c, error, reload } = useApi(`/companies/${id}`);

  async function setStatus(status, reason) {
    await api(`/companies/${id}/status`, { method: 'PATCH', body: { status, reason } });
    toast({ approved: 'Company approved', rejected: 'Company rejected', info_requested: 'Information requested' }[status]);
    reload();
    onChanged();
  }

  if (error) return <Card><ErrorNote error={error} /></Card>;
  if (!c) return <Card><Loading /></Card>;

  return (
    <Card title="Document review" action={<Badge status={c.status} />} className="sticky">
      <h3 className="panel-name">{c.name}</h3>
      <Details items={[
        ['Registration no.', c.registration_number],
        ['Address', c.address],
        ['Phone', c.phone],
        ['Email', c.email],
        ['Managers', c.managers.map((m) => m.full_name).join(', ') || null],
        ['Applied on', fmtDate(c.created_at)],
      ]} />

      <h4 className="sub-title">Documents</h4>
      {c.documents.length === 0 ? <p className="muted">No documents uploaded</p> : (
        <ul className="doc-list">
          {c.documents.map((d) => (
            <li key={d.id}>
              <button className="doc-link" onClick={() => openDocument(d.id).catch((e) => toast(e.message, 'error'))}>
                <FileText size={16} /> {label(d.type)}
              </button>
              <Badge status={d.status} />
            </li>
          ))}
        </ul>
      )}

      {c.rejection_reason && c.status !== 'approved' && <p className="note">Last note: {c.rejection_reason}</p>}
      <ReviewActions name={c.name} kind="company" status={c.status} onSetStatus={setStatus} />
    </Card>
  );
}
