// Left navigation with live counters
import { NavLink } from 'react-router-dom';
import {
  Building2, ClipboardList, FileBarChart, LayoutDashboard, Scale, ScrollText, Settings, ShieldAlert, Truck, UserCheck, Users,
} from 'lucide-react';

const SECTIONS = [
  [null, [
    ['/', 'Overview', LayoutDashboard],
  ]],
  ['Management', [
    ['/companies', 'Companies', Building2, 'companies_awaiting'],
    ['/drivers', 'Driver verification', UserCheck, 'drivers_in_queue'],
    ['/users', 'Users', Users],
    ['/jobs', 'Transport jobs', ClipboardList],
  ]],
  ['Monitoring', [
    ['/incidents', 'Incidents', ShieldAlert, 'open_incidents', 'red'],
  ]],
  ['Insights', [
    ['/reports', 'Reports', FileBarChart],
    ['/audit-log', 'Audit log', ScrollText],
  ]],
  ['System', [
    ['/driver-ranking', 'Driver ranking', Scale],
    ['/settings', 'Settings', Settings],
  ]],
];

export default function Sidebar({ counts, open, onNavigate }) {
  return (
    <aside className={open ? 'sidebar open' : 'sidebar'}>
      <div className="brand">
        <span className="brand-logo"><Truck size={20} /></span>
        <div>
          <strong>ContainerFlow</strong>
          <small>Admin console</small>
        </div>
      </div>
      <nav>
        {SECTIONS.map(([title, links]) => (
          <div key={title || 'main'} className="nav-group">
            {title && <div className="nav-section">{title}</div>}
            {links.map(([to, text, Icon, countKey, tone = 'amber']) => (
              <NavLink key={to} to={to} end={to === '/'} onClick={onNavigate}>
                <Icon size={18} />
                <span>{text}</span>
                {countKey && counts[countKey] > 0 && <span className={`nav-count tone-${tone}`}>{counts[countKey]}</span>}
              </NavLink>
            ))}
          </div>
        ))}
      </nav>
    </aside>
  );
}
