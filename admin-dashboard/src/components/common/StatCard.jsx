// Overview metric tile (clickable)
import { Link } from 'react-router-dom';

export default function StatCard({ icon: Icon, tone = 'blue', label, value, note, to, alert }) {
  const body = (
    <>
      <div className="stat-top">
        <span>{label}</span>
        <span className={`stat-icon tone-${tone}`}><Icon size={20} /></span>
      </div>
      <strong className={alert ? 'text-red' : ''}>{value}</strong>
      {note && <small>{note}</small>}
    </>
  );
  return to ? <Link to={to} className="stat">{body}</Link> : <div className="stat">{body}</div>;
}
