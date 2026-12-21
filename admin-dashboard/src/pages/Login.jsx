import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { ClipboardList, Eye, EyeOff, ShieldCheck, Truck, UserCheck } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { ErrorNote } from '../components/common/Card';

export default function Login() {
  const { login } = useAuth();
  const navigate = useNavigate();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [show, setShow] = useState(false);
  const [error, setError] = useState(null);
  const [busy, setBusy] = useState(false);

  async function submit(e) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await login(email.trim(), password);
      navigate('/');
    } catch (err) {
      setError(err.message);
      setBusy(false);
    }
  }

  return (
    <div className="login-page">
      <div className="login-hero">
        <div className="brand light"><span className="brand-logo"><Truck size={20} /></span><strong>ContainerFlow</strong></div>
        <div>
          <h1>Smart container transport, managed in one place.</h1>
          <ul>
            <li><UserCheck size={18} /> Verify drivers and transport companies</li>
            <li><ClipboardList size={18} /> Monitor transport jobs from pickup to delivery</li>
            <li><ShieldCheck size={18} /> React quickly to emergencies and delays</li>
          </ul>
        </div>
        <small>Colombo Port · Sri Lanka</small>
      </div>

      <div className="login-form-wrap">
        <form className="login-card" onSubmit={submit}>
          <h2>Admin sign in</h2>
          <p className="muted">Welcome back! Sign in to continue.</p>
          <label className="field">
            <span>Email address</span>
            <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoFocus autoComplete="username" />
          </label>
          <label className="field">
            <span>Password</span>
            <div className="password">
              <input type={show ? 'text' : 'password'} value={password} onChange={(e) => setPassword(e.target.value)} required autoComplete="current-password" />
              <button type="button" className="icon-btn" onClick={() => setShow(!show)} aria-label={show ? 'Hide password' : 'Show password'}>
                {show ? <EyeOff size={18} /> : <Eye size={18} />}
              </button>
            </div>
          </label>
          <ErrorNote error={error} />
          <button className="btn btn-primary btn-block" disabled={busy}>{busy ? 'Signing in…' : 'Login'}</button>
        </form>
      </div>
    </div>
  );
}
