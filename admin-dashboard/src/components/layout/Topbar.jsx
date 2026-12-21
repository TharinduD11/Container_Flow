// Top bar: menu button (mobile), global search, alerts bell and account menu
import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { Bell, ChevronDown, LogOut, Menu, Search, Settings } from 'lucide-react';
import { api } from '../../api/client';
import { useAuth } from '../../context/AuthContext';
import { initials } from '../../utils/format';
import Badge from '../common/Badge';

function useClickOutside(ref, onOutside) {
  useEffect(() => {
    const handler = (e) => ref.current && !ref.current.contains(e.target) && onOutside();
    document.addEventListener('mousedown', handler);
    return () => document.removeEventListener('mousedown', handler);
  }, [ref, onOutside]);
}

export default function Topbar({ openIncidents, onMenu }) {
  return (
    <header className="topbar">
      <button className="icon-btn menu-btn" onClick={onMenu} aria-label="Open menu"><Menu size={20} /></button>
      <GlobalSearch />
      <div className="topbar-right">
        <Link to="/incidents" className="icon-btn bell" title="Open incidents">
          <Bell size={20} />
          {openIncidents > 0 && <span className="bell-dot">{openIncidents}</span>}
        </Link>
        <AccountMenu />
      </div>
    </header>
  );
}

function AccountMenu() {
  const { user, logout } = useAuth();
  const [open, setOpen] = useState(false);
  const box = useRef(null);
  useClickOutside(box, () => setOpen(false));

  return (
    <div className="account" ref={box}>
      <button className="account-btn" onClick={() => setOpen(!open)}>
        <span className="avatar">{initials(user.full_name)}</span>
        <span className="account-name"><strong>{user.full_name}</strong><small>Administrator</small></span>
        <ChevronDown size={16} />
      </button>
      {open && (
        <div className="menu">
          <Link to="/settings" onClick={() => setOpen(false)}><Settings size={16} /> Settings</Link>
          <button onClick={logout}><LogOut size={16} /> Log out</button>
        </div>
      )}
    </div>
  );
}

function GlobalSearch() {
  const [q, setQ] = useState('');
  const [results, setResults] = useState(null);
  const navigate = useNavigate();
  const box = useRef(null);
  useClickOutside(box, () => setResults(null));

  useEffect(() => {
    if (q.trim().length < 2) return setResults(null);
    const t = setTimeout(() => api(`/dashboard/search?q=${encodeURIComponent(q.trim())}`).then(setResults).catch(() => {}), 250);
    return () => clearTimeout(t);
  }, [q]);

  const go = (path) => { setQ(''); setResults(null); navigate(path); };
  const none = results && !results.companies.length && !results.drivers.length && !results.jobs.length;

  return (
    <div className="search" ref={box}>
      <Search size={18} />
      <input placeholder="Search companies, drivers, jobs…" value={q} onChange={(e) => setQ(e.target.value)} />
      {results && (
        <div className="search-results">
          {none && <div className="muted pad">No matches for “{q}”</div>}
          {results.companies.map((c) => (
            <button key={`c${c.id}`} onClick={() => go(`/companies?id=${c.id}`)}>
              <span><small>Company</small>{c.name}</span><Badge status={c.status} />
            </button>
          ))}
          {results.drivers.map((d) => (
            <button key={`d${d.id}`} onClick={() => go(`/drivers?id=${d.id}`)}>
              <span><small>Driver</small>{d.full_name}</span><Badge status={d.verification_status} />
            </button>
          ))}
          {results.jobs.map((j) => (
            <button key={`j${j.id}`} onClick={() => go(`/jobs?id=${j.id}`)}>
              <span><small>Job</small>{j.job_code} · {j.pickup_location} → {j.delivery_location}</span><Badge status={j.status} />
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
