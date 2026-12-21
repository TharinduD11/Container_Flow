// Approve / request information / reject buttons used for companies and drivers
import { useState } from 'react';
import { Check, MessageSquareWarning, X } from 'lucide-react';
import { ConfirmDialog, ReasonDialog } from './Dialog';

export default function ReviewActions({ name, kind, status, onSetStatus }) {
  const [dialog, setDialog] = useState(null);
  const approved = status === 'approved';

  return (
    <div className="panel-actions">
      {!approved && (
        <button className="btn btn-primary btn-block" onClick={() => setDialog('approve')}><Check size={18} /> Approve {kind}</button>
      )}
      {!approved && (
        <button className="btn btn-outline btn-block" onClick={() => setDialog('info_requested')}><MessageSquareWarning size={18} /> Request more information</button>
      )}
      {status !== 'rejected' && (
        <button className="btn btn-danger btn-block" onClick={() => setDialog('rejected')}>
          <X size={18} /> {approved ? 'Revoke approval' : 'Reject with reason'}
        </button>
      )}

      {dialog === 'approve' && (
        <ConfirmDialog title={`Approve ${name}?`} confirmText={`Approve ${kind}`}
          message={kind === 'driver' ? 'The driver will be able to accept transport jobs. Their pending documents will be marked as accepted.'
            : 'The company managers will be able to create jobs and manage drivers.'}
          onConfirm={() => onSetStatus('approved')} onClose={() => setDialog(null)} />
      )}
      {(dialog === 'rejected' || dialog === 'info_requested') && (
        <ReasonDialog
          title={dialog === 'rejected' ? `${approved ? 'Revoke' : 'Reject'} ${name}` : `Request information from ${name}`}
          description={dialog === 'rejected' ? `The ${kind} will be notified with your reason.` : 'They will be asked to update their application.'}
          confirmText={dialog === 'rejected' ? (approved ? 'Revoke' : 'Reject') : 'Send request'}
          danger={dialog === 'rejected'}
          onSubmit={(reason) => onSetStatus(dialog, reason)}
          onClose={() => setDialog(null)} />
      )}
    </div>
  );
}
