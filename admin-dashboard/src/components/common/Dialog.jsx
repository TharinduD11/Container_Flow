// Modal dialogs: generic Modal, ReasonDialog (reject / request info) and ConfirmDialog
import { useState } from 'react';
import { X } from 'lucide-react';
import { ErrorNote } from './Card';

export function Modal({ title, onClose, children }) {
  return (
    <div className="overlay" onMouseDown={onClose}>
      <div className="dialog" onMouseDown={(e) => e.stopPropagation()} role="dialog" aria-label={title}>
        <div className="dialog-head">
          <h2>{title}</h2>
          <button className="icon-btn" onClick={onClose} aria-label="Close"><X size={18} /></button>
        </div>
        {children}
      </div>
    </div>
  );
}

// Runs an async action, shows its error, closes on success
function useSubmit(onSubmit, onClose) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  async function run(...args) {
    setBusy(true);
    setError(null);
    try {
      await onSubmit(...args);
      onClose();
    } catch (e) {
      setError(e.message);
      setBusy(false);
    }
  }
  return { busy, error, run };
}

export function ReasonDialog({ title, description, confirmText, danger, onSubmit, onClose }) {
  const [reason, setReason] = useState('');
  const { busy, error, run } = useSubmit(onSubmit, onClose);
  return (
    <Modal title={title} onClose={onClose}>
      <form onSubmit={(e) => { e.preventDefault(); run(reason.trim()); }}>
        {description && <p className="muted">{description}</p>}
        <label className="field">
          <span>Reason (shown to the applicant)</span>
          <textarea rows={4} value={reason} onChange={(e) => setReason(e.target.value)} autoFocus />
        </label>
        <ErrorNote error={error} />
        <div className="dialog-actions">
          <button type="button" className="btn btn-light" onClick={onClose}>Cancel</button>
          <button className={danger ? 'btn btn-danger-solid' : 'btn btn-primary'} disabled={busy || !reason.trim()}>
            {busy ? 'Saving…' : confirmText}
          </button>
        </div>
      </form>
    </Modal>
  );
}

export function ConfirmDialog({ title, message, confirmText = 'Confirm', danger, onConfirm, onClose }) {
  const { busy, error, run } = useSubmit(onConfirm, onClose);
  return (
    <Modal title={title} onClose={onClose}>
      <p>{message}</p>
      <ErrorNote error={error} />
      <div className="dialog-actions">
        <button className="btn btn-light" onClick={onClose}>Cancel</button>
        <button className={danger ? 'btn btn-danger-solid' : 'btn btn-primary'} disabled={busy} onClick={() => run()}>
          {busy ? 'Saving…' : confirmText}
        </button>
      </div>
    </Modal>
  );
}
