import { useState } from 'react';
import { KeyRound, Server, UserCircle } from 'lucide-react';
import { api } from '../api/client';
import { useAuth } from '../context/AuthContext';
import { useApi } from '../hooks/useApi';
import { fmtDateTime } from '../utils/format';
import { Card, Details, ErrorNote, PageHeader } from '../components/common/Card';
import { useToast } from '../components/common/Toast';

export default function Settings() {
  const { user } = useAuth();
  const health = useApi('/health');

  return (
    <>
      <PageHeader crumb="System / Settings" title="Settings" />
      <div className="grid-2 even">
        <Card title="Your profile" icon={UserCircle}>
          <Details items={[['Name', user.full_name], ['Email', user.email], ['Phone', user.phone], ['Role', 'Administrator']]} />
        </Card>
        <ChangePassword />
        <Card title="System status" icon={Server}>
          <Details items={[
            ['API', health.error ? 'Not reachable' : health.data ? 'Online' : 'Checking…'],
            ['Server time', health.data ? fmtDateTime(health.data.time) : '—'],
            ['Database', 'PostgreSQL · container_transport_db'],
          ]} />
        </Card>
      </div>
    </>
  );
}

function ChangePassword() {
  const toast = useToast();
  const [form, setForm] = useState({ current_password: '', new_password: '', confirm: '' });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  async function submit(e) {
    e.preventDefault();
    if (form.new_password !== form.confirm) return setError('New passwords do not match');
    setBusy(true);
    setError(null);
    try {
      await api('/auth/password', { method: 'PATCH', body: { current_password: form.current_password, new_password: form.new_password } });
      toast('Password updated');
      setForm({ current_password: '', new_password: '', confirm: '' });
    } catch (err) {
      setError(err.message);
    }
    setBusy(false);
  }

  return (
    <Card title="Change password" icon={KeyRound}>
      <form onSubmit={submit}>
        <label className="field"><span>Current password</span><input type="password" value={form.current_password} onChange={set('current_password')} required autoComplete="current-password" /></label>
        <label className="field"><span>New password (min. 8 characters)</span><input type="password" value={form.new_password} onChange={set('new_password')} minLength={8} required autoComplete="new-password" /></label>
        <label className="field"><span>Confirm new password</span><input type="password" value={form.confirm} onChange={set('confirm')} required autoComplete="new-password" /></label>
        <ErrorNote error={error} />
        <button className="btn btn-primary" disabled={busy}>{busy ? 'Saving…' : 'Update password'}</button>
      </form>
    </Card>
  );
}
