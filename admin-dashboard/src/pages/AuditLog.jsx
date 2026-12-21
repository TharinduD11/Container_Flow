import { useState } from 'react';
import { Download, ScrollText } from 'lucide-react';
import { useApi } from '../hooks/useApi';
import { downloadCsv, fmtDateTime, label } from '../utils/format';
import { Card, Empty, ErrorNote, Loading, PageHeader, Pager, SearchInput } from '../components/common/Card';

export default function AuditLog() {
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const list = useApi(`/audit-log?search=${encodeURIComponent(search)}&page=${page}&limit=25`);

  function exportCsv() {
    downloadCsv('audit-log.csv', list.data.data.map((a) => ({
      time: a.created_at, user: a.user_name, role: a.user_role, action: a.action, target: a.target_label,
      details: a.details ? JSON.stringify(a.details) : '',
    })));
  }

  return (
    <>
      <PageHeader crumb="Insights / Audit log" title="Audit log" subtitle="Every important action is recorded for accountability.">
        <SearchInput placeholder="Search action, user or target" value={search} onChange={(v) => { setSearch(v); setPage(1); }} />
        <button className="btn btn-light" onClick={exportCsv} disabled={!list.data?.data.length}><Download size={16} /> Export</button>
      </PageHeader>
      <ErrorNote error={list.error} />
      <Card flush>
        {!list.data ? <Loading /> : list.data.data.length === 0 ? <Empty text="No entries" icon={ScrollText} /> : (
          <table>
            <thead><tr><th>Time</th><th>User</th><th>Action</th><th>Target</th></tr></thead>
            <tbody>
              {list.data.data.map((a) => (
                <tr key={a.id}>
                  <td className="nowrap">{fmtDateTime(a.created_at)}</td>
                  <td><strong>{a.user_name || 'System'}</strong><small className="cell-sub">{label(a.user_role)}</small></td>
                  <td>{a.action}{(a.details?.reason || a.details?.note) && <small className="cell-sub">“{a.details.reason || a.details.note}”</small>}</td>
                  <td>{a.target_label || '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
        {list.data && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
      </Card>
    </>
  );
}
