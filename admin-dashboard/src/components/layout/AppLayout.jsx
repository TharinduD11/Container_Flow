// Page frame: sidebar + top bar + routed page
import { useEffect, useState } from 'react';
import { Outlet, useLocation } from 'react-router-dom';
import { api } from '../../api/client';
import Sidebar from './Sidebar';
import Topbar from './Topbar';

export default function AppLayout() {
  const location = useLocation();
  const [counts, setCounts] = useState({});
  const [menuOpen, setMenuOpen] = useState(false);

  // Sidebar counters: refresh on page change, after any saved action, and every 30 s
  useEffect(() => {
    const load = () => api('/dashboard/overview').then((o) => setCounts(o.stats)).catch(() => {});
    load();
    window.addEventListener('cf:changed', load);
    const timer = setInterval(load, 30000);
    return () => { window.removeEventListener('cf:changed', load); clearInterval(timer); };
  }, [location.pathname]);

  return (
    <div className="shell">
      <Sidebar counts={counts} open={menuOpen} onNavigate={() => setMenuOpen(false)} />
      {menuOpen && <div className="sidebar-backdrop" onClick={() => setMenuOpen(false)} />}
      <div className="main">
        <Topbar openIncidents={counts.open_incidents} onMenu={() => setMenuOpen(true)} />
        <main className="content">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
