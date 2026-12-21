// Coloured status pill
import { label } from '../../utils/format';

const TONE = {
  pending: 'amber', info_requested: 'amber', to_review: 'amber', delayed: 'amber', in_progress: 'amber', maintenance: 'amber', expiring: 'amber',
  under_review: 'blue', assigned: 'blue', accepted: 'blue', on_the_way: 'blue', picked_up: 'blue', on_trip: 'blue', admin: 'blue',
  approved: 'green', delivered: 'green', completed: 'green', resolved: 'green', available: 'green', active: 'green', manager: 'green',
  rejected: 'red', cancelled: 'red', open: 'red', disabled: 'red', expired: 'red',
  driver: 'gray',
};
const TEXT = { info_requested: 'Info requested', on_the_way: 'On the way', to_review: 'To review' };

export default function Badge({ status, text }) {
  return <span className={`badge badge-${TONE[status] || 'gray'}`}>{text || TEXT[status] || label(status)}</span>;
}
