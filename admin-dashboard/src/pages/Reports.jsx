import { Bar, CartesianGrid, ComposedChart, Legend, Line, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { BarChart3, Building2, Download, FileWarning, Star, Wallet } from 'lucide-react';
import { useApi } from '../hooks/useApi';
import { downloadCsv, fmtDate, fmtLKR, label } from '../utils/format';
import { Card, Empty, ErrorNote, Loading, PageHeader } from '../components/common/Card';
import Badge from '../components/common/Badge';
import StatCard from '../components/common/StatCard';

const monthName = (ym) => new Date(`${ym}-01`).toLocaleDateString('en-GB', { month: 'short' });

export default function Reports() {
  const { data, error } = useApi('/dashboard/reports');
  if (error) return <ErrorNote error={error} />;
  if (!data) return <Loading />;

  const months = data.jobs_per_month.map((m) => ({ ...m, name: monthName(m.month) }));
  const totals = months.reduce((t, m) => ({ jobs: t.jobs + m.total, done: t.done + m.completed, revenue: t.revenue + m.revenue_lkr }), { jobs: 0, done: 0, revenue: 0 });
  const rate = totals.jobs ? Math.round((totals.done / totals.jobs) * 100) : 0;

  return (
    <>
      <PageHeader crumb="Insights / Reports" title="Reports" subtitle="Last 12 months of transport activity.">
        <button className="btn btn-light" onClick={() => downloadCsv('jobs-per-month.csv', data.jobs_per_month)}><Download size={16} /> Export CSV</button>
      </PageHeader>

      <div className="stats">
        <StatCard icon={BarChart3} tone="blue" label="Total jobs" value={totals.jobs} note="Scheduled in the last 12 months" />
        <StatCard icon={BarChart3} tone="green" label="Completion rate" value={`${rate}%`} note={`${totals.done} jobs delivered`} />
        <StatCard icon={Wallet} tone="purple" label="Completed job value" value={fmtLKR(totals.revenue)} note="Sum of delivered job prices" />
        <StatCard icon={FileWarning} tone="amber" label="Documents expiring" value={data.expiring_documents.length} note="Within the next 30 days" />
      </div>

      <div className="grid-2">
        <Card title="Jobs per month" icon={BarChart3}>
          {months.length === 0 ? <Empty /> : (
            <ResponsiveContainer width="100%" height={280}>
              <ComposedChart data={months} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#e4e8ee" />
                <XAxis dataKey="name" tickLine={false} axisLine={false} fontSize={12} />
                <YAxis yAxisId="jobs" allowDecimals={false} tickLine={false} axisLine={false} fontSize={12} />
                <YAxis yAxisId="lkr" orientation="right" tickLine={false} axisLine={false} fontSize={11} tickFormatter={(v) => `${v / 1000}k`} />
                <Tooltip formatter={(v, n) => (n === 'Value (LKR)' ? fmtLKR(v) : v)} />
                <Legend iconType="circle" />
                <Bar yAxisId="jobs" dataKey="total" name="All jobs" fill="#bcd4fb" radius={[6, 6, 0, 0]} />
                <Bar yAxisId="jobs" dataKey="completed" name="Completed" fill="#12805c" radius={[6, 6, 0, 0]} />
                <Line yAxisId="lkr" dataKey="revenue_lkr" name="Value (LKR)" stroke="#7c3aed" strokeWidth={2} dot={false} />
              </ComposedChart>
            </ResponsiveContainer>
          )}
        </Card>

        <Card title="Top rated drivers" icon={Star} flush>
          {data.top_drivers.length === 0 ? <Empty text="No ratings yet" /> : (
            <table>
              <thead><tr><th>#</th><th>Driver</th><th>Rating</th><th>Jobs</th></tr></thead>
              <tbody>
                {data.top_drivers.map((d, i) => (
                  <tr key={d.id}><td>{i + 1}</td><td><strong>{d.full_name}</strong></td><td><span className="rating"><Star size={14} /> {d.avg_rating}</span></td><td>{d.completed_jobs}</td></tr>
                ))}
              </tbody>
            </table>
          )}
        </Card>

        <Card title="Jobs per company" icon={Building2} flush>
          {data.jobs_per_company.length === 0 ? <Empty text="No companies yet" /> : (
          <table>
            <thead><tr><th>Company</th><th>Jobs</th><th>Completed</th><th>Completion</th></tr></thead>
            <tbody>
              {data.jobs_per_company.map((c) => {
                const pct = c.jobs ? Math.round((c.completed / c.jobs) * 100) : 0;
                return (
                  <tr key={c.id}>
                    <td><strong>{c.name}</strong></td><td>{c.jobs}</td><td>{c.completed}</td>
                    <td><div className="progress"><div style={{ width: `${pct}%` }} /></div><small className="muted">{pct}%</small></td>
                  </tr>
                );
              })}
            </tbody>
          </table>
          )}
        </Card>

        <Card title="Driver documents expiring within 30 days" icon={FileWarning} flush>
          {data.expiring_documents.length === 0 ? <Empty text="No documents expiring soon" /> : (
            <table>
              <thead><tr><th>Driver</th><th>Document</th><th>Expiry</th><th /></tr></thead>
              <tbody>
                {data.expiring_documents.map((d) => (
                  <tr key={d.id}>
                    <td><strong>{d.driver_name}</strong></td><td>{label(d.type)}</td><td>{fmtDate(d.expiry_date)}</td>
                    <td><Badge status={new Date(d.expiry_date) < new Date() ? 'expired' : 'expiring'} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </Card>
      </div>
    </>
  );
}
