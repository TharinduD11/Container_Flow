import { Link } from 'react-router-dom';
import { Area, AreaChart, CartesianGrid, Cell, Legend, Pie, PieChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { Activity, AlertTriangle, Building2, ClipboardCheck, ShieldAlert, TrendingUp, Truck, UserCheck } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { useApi } from '../hooks/useApi';
import { fmtDate, label, timeAgo } from '../utils/format';
import { Card, Empty, ErrorNote, Loading, PageHeader } from '../components/common/Card';
import Badge from '../components/common/Badge';
import StatCard from '../components/common/StatCard';

const ALERT = {
  accident: ['red', 'Accident reported'], breakdown: ['red', 'Breakdown reported'], delay: ['amber', 'Delay reported'],
  load_issue: ['amber', 'Load issue reported'], complaint: ['blue', 'Complaint submitted'], other: ['blue', 'Issue reported'],
};
const TYPE_TEXT = { company: 'Company', driver: 'Driver', independent_driver: 'Independent driver' };
const STATUS_COLORS = { Pending: '#94a3b8', Active: '#1677ff', Completed: '#12805c', Delayed: '#d97706', Cancelled: '#dc2626' };

const tone = (action) =>
  /approved|resolved|enabled/i.test(action) ? 'green'
    : /reject|disabled|emergency|accident|revoke/i.test(action) ? 'red'
      : /information|delay|review/i.test(action) ? 'amber' : 'blue';

function greeting() {
  const h = new Date().getHours();
  return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
}

export default function Overview() {
  const { user } = useAuth();
  const { data, error } = useApi('/dashboard/overview', { refreshMs: 30000 });

  if (error) return <ErrorNote error={error} />;
  if (!data) return <Loading />;
  const { stats: s, pending_approvals, alerts, jobs_by_status: js, recent_activity, jobs_last_7_days } = data;

  const pie = [['Pending', js.pending], ['Active', js.active], ['Completed', js.completed], ['Delayed', js.delayed], ['Cancelled', js.cancelled]]
    .map(([name, value]) => ({ name, value })).filter((x) => x.value > 0);
  const trend = jobs_last_7_days.map((d) => ({ ...d, label: new Date(d.day).toLocaleDateString('en-GB', { weekday: 'short' }) }));

  return (
    <>
      <PageHeader crumb="Administrator / Overview" title="Overview" subtitle={`${greeting()}, ${user.full_name.split(' ')[0]}. Here is what needs your attention today.`} />

      <div className="stats">
        <StatCard icon={Building2} tone="blue" label="Registered companies" value={s.registered_companies}
          note={`${s.companies_awaiting} awaiting approval`} to="/companies" />
        <StatCard icon={UserCheck} tone="green" label="Verified drivers" value={s.verified_drivers}
          note={`${s.drivers_in_queue} applications in queue`} to="/drivers" />
        <StatCard icon={Truck} tone="purple" label="Jobs in progress" value={s.jobs_in_progress}
          note={`${s.jobs_delayed} delayed`} to="/jobs" />
        <StatCard icon={ShieldAlert} tone="red" label="Open incidents" value={s.open_incidents} alert={s.open_incidents > 0}
          note="Emergency and delay reports" to="/incidents" />
      </div>

      <div className="grid-2">
        <Card title="Pending approvals" icon={ClipboardCheck} action={<Link to="/drivers">View all</Link>} flush>
          {pending_approvals.length === 0 ? <Empty text="No applications waiting — all caught up" /> : (
            <table>
              <thead><tr><th>Type</th><th>Name</th><th>Submitted</th><th>Status</th><th /></tr></thead>
              <tbody>
                {pending_approvals.map((p, i) => (
                  <tr key={`${p.type}${p.id}`}>
                    <td>{TYPE_TEXT[p.type]}</td>
                    <td><strong>{p.name}</strong></td>
                    <td>{fmtDate(p.submitted_at)}</td>
                    <td><Badge status={p.status} /></td>
                    <td className="right">
                      <button className={i === 0 ? 'btn btn-primary btn-sm' : 'btn btn-light btn-sm'}
                        onClick={() => navigate(p.type === 'company' ? `/companies?id=${p.id}` : `/drivers?id=${p.id}`)}>Review</button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </Card>

        <Card title="Alerts and issues" icon={AlertTriangle} action={<Link to="/incidents">View all</Link>}>
          {alerts.length === 0 ? <Empty text="No open incidents" /> : (
            <ul className="feed">
              {alerts.map((a) => (
                <li key={a.id}>
                  <span className={`dot dot-${ALERT[a.type][0]}`} />
                  <div>
                    <strong>{ALERT[a.type][1]}</strong>
                    <small>{[a.job_code && `Job ${a.job_code}`, a.company_name, timeAgo(a.created_at)].filter(Boolean).join(' · ')}</small>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </Card>

        <Card title="Jobs in the last 7 days" icon={TrendingUp}>
          <div className="chart">
            <ResponsiveContainer width="100%" height={240}>
              <AreaChart data={trend} margin={{ top: 10, right: 10, left: -20, bottom: 0 }}>
                <defs>
                  <linearGradient id="gScheduled" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#1677ff" stopOpacity={0.3} /><stop offset="100%" stopColor="#1677ff" stopOpacity={0} /></linearGradient>
                  <linearGradient id="gDelivered" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#12805c" stopOpacity={0.3} /><stop offset="100%" stopColor="#12805c" stopOpacity={0} /></linearGradient>
                </defs>
                <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#e4e8ee" />
                <XAxis dataKey="label" tickLine={false} axisLine={false} fontSize={12} />
                <YAxis allowDecimals={false} tickLine={false} axisLine={false} fontSize={12} />
                <Tooltip />
                <Legend iconType="circle" />
                <Area type="monotone" dataKey="scheduled" name="Scheduled pickups" stroke="#1677ff" fill="url(#gScheduled)" strokeWidth={2} />
                <Area type="monotone" dataKey="delivered" name="Delivered" stroke="#12805c" fill="url(#gDelivered)" strokeWidth={2} />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </Card>

        <Card title="Transport jobs by status" icon={Activity}>
          {pie.length === 0 ? <Empty text="No transport jobs yet" /> : (
          <div className="chart">
            <ResponsiveContainer width="100%" height={240}>
              <PieChart>
                <Pie data={pie} dataKey="value" nameKey="name" innerRadius={60} outerRadius={90} paddingAngle={2}>
                  {pie.map((p) => <Cell key={p.name} fill={STATUS_COLORS[p.name]} />)}
                </Pie>
                <Tooltip />
                <Legend iconType="circle" layout="vertical" align="right" verticalAlign="middle" />
              </PieChart>
            </ResponsiveContainer>
          </div>
          )}
        </Card>

        <Card title="Recent activity" icon={Activity} action={<Link to="/audit-log">Audit log</Link>}>
          {recent_activity.length === 0 ? <Empty /> : (
            <ul className="feed">
              {recent_activity.map((a) => (
                <li key={a.id}>
                  <span className={`dot dot-${tone(a.action)}`} />
                  <div>
                    <span>{a.action}{a.target_label ? ` — ${a.target_label}` : ''}</span>
                    <small>{a.user_name || 'System'} ({label(a.user_role)}) · {timeAgo(a.created_at)}</small>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </>
  );
}
