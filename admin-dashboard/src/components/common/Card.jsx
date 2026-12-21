// Page and card building blocks
import { AlertCircle, Inbox, Loader2 } from 'lucide-react';

export function PageHeader({ crumb, title, subtitle, children }) {
  return (
    <div className="page-header">
      <div>
        {crumb && <div className="crumb">{crumb}</div>}
        <h1>{title}</h1>
        {subtitle && <p className="subtitle">{subtitle}</p>}
      </div>
      {children && <div className="page-actions">{children}</div>}
    </div>
  );
}

export function Card({ title, icon: Icon, action, children, className = '', flush }) {
  return (
    <section className={`card ${flush ? 'flush' : ''} ${className}`}>
      {(title || action) && (
        <div className="card-head">
          <h2>{Icon && <Icon size={18} />}{title}</h2>
          {action}
        </div>
      )}
      {children}
    </section>
  );
}

export function Tabs({ value, onChange, options }) {
  return (
    <div className="tabs">
      {options.map(([v, text, count]) => (
        <button key={v} className={value === v ? 'tab active' : 'tab'} onClick={() => onChange(v)}>
          {text}{count != null && <span className="tab-count">{count}</span>}
        </button>
      ))}
    </div>
  );
}

export function SearchInput({ value, onChange, placeholder }) {
  return <input className="input-search" placeholder={placeholder} value={value} onChange={(e) => onChange(e.target.value)} />;
}

export function Empty({ text = 'Nothing to show', icon: Icon = Inbox }) {
  return <div className="empty"><Icon size={28} /><span>{text}</span></div>;
}

export function Loading() {
  return <div className="loading"><Loader2 size={20} className="spin" /> Loading…</div>;
}

export function ErrorNote({ error }) {
  return error ? <div className="error-note"><AlertCircle size={16} />{error}</div> : null;
}

export function Pager({ page, total, limit, onPage }) {
  const pages = Math.max(Math.ceil(total / limit), 1);
  return (
    <div className="pager">
      <span className="muted">{total} record{total === 1 ? '' : 's'}</span>
      {pages > 1 && (
        <div className="pager-buttons">
          <button className="btn btn-light btn-sm" disabled={page <= 1} onClick={() => onPage(page - 1)}>Previous</button>
          <span className="muted">Page {page} of {pages}</span>
          <button className="btn btn-light btn-sm" disabled={page >= pages} onClick={() => onPage(page + 1)}>Next</button>
        </div>
      )}
    </div>
  );
}

// Label / value list used in detail panels
export function Details({ items }) {
  return (
    <dl className="details">
      {items.filter(Boolean).map(([k, v]) => (
        <div key={k}><dt>{k}</dt><dd>{v ?? '—'}</dd></div>
      ))}
    </dl>
  );
}
