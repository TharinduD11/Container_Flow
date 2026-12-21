import { useState } from 'react';
import { UserPlus, Users as UsersIcon } from 'lucide-react';
import { api } from '../api/client';
import { useAuth } from '../context/AuthContext';
import { useApi } from '../hooks/useApi';
import { fmtDate, initials, timeAgo } from '../utils/format';
import { Card, Empty, ErrorNote, Loading, PageHeader, Pager, SearchInput, Tabs } from '../components/common/Card';
import Badge from '../components/common/Badge';
import { ConfirmDialog, Modal } from '../components/common/Dialog';
import { useToast } from '../components/common/Toast';

const ROLES = [['', 'All users'], ['admin', 'Admins'], ['manager', 'Managers'], ['driver', 'Drivers']];

export default function Users() {
  const { user: me } = useAuth();
  const toast = useToast();
  const [role, setRole] = useState('');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [confirm, setConfirm] = useState(null);
  const [adding, setAdding] = useState(false);
  const list = useApi(`/users?role=${role}&search=${encodeURIComponent(search)}&page=${page}`);

  async function toggle(u) {
    await api(`/users/${u.id}/active`, { method: 'PATCH', body: { is_active: !u.is_active } });
    toast(u.is_active ? `${u.full_name} disabled` : `${u.full_name} enabled`);
    list.reload();
  }

  return (
    <>
      <PageHeader crumb="Management / Users" title="User management" subtitle="Admins, company managers and drivers who can sign in.">
        <SearchInput placeholder="Search name or email" value={search} onChange={(v) => { setSearch(v); setPage(1); }} />
        <button className="btn btn-primary" onClick={() => setAdding(true)}><UserPlus size={18} /> Add admin</button>
      </PageHeader>
      <Tabs value={role} onChange={(v) => { setRole(v); setPage(1); }} options={ROLES} />
      <ErrorNote error={list.error} />

      <Card flush>
        {!list.data ? <Loading /> : list.data.data.length === 0 ? <Empty text="No users found" icon={UsersIcon} /> : (
          <table>
            <thead><tr><th>Name</th><th>Role</th><th>Company</th><th>Joined</th><th>Last login</th><th>Status</th><th /></tr></thead>
            <tbody>
              {list.data.data.map((u) => (
                <tr key={u.id} className={u.is_active ? '' : 'dimmed'}>
                  <td>
                    <div className="person"><span className="avatar sm">{initials(u.full_name)}</span>
                      <div><strong>{u.full_name}{u.id === me.id && <span className="muted"> (you)</span>}</strong><small className="cell-sub">{u.email}</small></div>
                    </div>
                  </td>
                  <td><Badge status={u.role} /></td>
                  <td>{u.company_name || '—'}</td>
                  <td>{fmtDate(u.created_at)}</td>
                  <td>{u.last_login_at ? timeAgo(u.last_login_at) : 'Never'}</td>
                  <td><Badge status={u.is_active ? 'active' : 'disabled'} /></td>
                  <td className="right">
                    {u.id !== me.id && (
                      <button className={u.is_active ? 'btn btn-danger btn-sm' : 'btn btn-light btn-sm'} onClick={() => setConfirm(u)}>
                        {u.is_active ? 'Disable' : 'Enable'}
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
        {list.data && <Pager page={page} total={list.data.total} limit={list.data.limit} onPage={setPage} />}
      </Card>

      {confirm && (
        <ConfirmDialog
          title={`${confirm.is_active ? 'Disable' : 'Enable'} ${confirm.full_name}?`}
          message={confirm.is_active ? 'They will not be able to sign in until the account is enabled again.' : 'They will be able to sign in again.'}
          confirmText={confirm.is_active ? 'Disable account' : 'Enable account'} danger={confirm.is_active}
          onConfirm={() => toggle(confirm)} onClose={() => setConfirm(null)} />
      )}
      {adding && <AddAdminDialog onClose={() => setAdding(false)} onSaved={() => { toast('Admin account created'); list.reload(); }} />}
    </>
  );
}

function AddAdminDialog({ onClose, onSaved }) {
  const [form, setForm] = useState({ full_name: '', email: '', phone: '', password: '' });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  async function submit(e) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await api('/users', { method: 'POST', body: form });
      onSaved();
      onClose();
    } catch (err) {
      setError(err.message);
      setBusy(false);
    }
  }

  return (
    <Modal title="Add administrator" onClose={onClose}>
      <form onSubmit={submit}>
        <p className="muted">Managers and drivers register through the mobile app. Use this only for other administrators.</p>
        <label className="field"><span>Full name</span><input value={form.full_name} onChange={set('full_name')} required autoFocus /></label>
        <label className="field"><span>Email</span><input type="email" value={form.email} onChange={set('email')} required /></label>
        <label className="field"><span>Phone (optional)</span><input value={form.phone} onChange={set('phone')} /></label>
        <label className="field"><span>Temporary password (min. 8 characters)</span><input type="password" value={form.password} onChange={set('password')} minLength={8} required autoComplete="new-password" /></label>
        <ErrorNote error={error} />
        <div className="dialog-actions">
          <button type="button" className="btn btn-light" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>{busy ? 'Creating…' : 'Create admin'}</button>
        </div>
      </form>
    </Modal>
  );
}
