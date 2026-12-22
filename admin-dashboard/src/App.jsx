// Routes: login page when signed out, admin pages when signed in
import { Navigate, Route, Routes } from 'react-router-dom';
import { useAuth } from './context/AuthContext';
import AppLayout from './components/layout/AppLayout';
import { Loading } from './components/common/Card';
import Login from './pages/Login';
import Overview from './pages/Overview';
import Companies from './pages/Companies';
import Drivers from './pages/Drivers';
import Users from './pages/Users';
import Jobs from './pages/Jobs';
import Incidents from './pages/Incidents';
import Reports from './pages/Reports';
import AuditLog from './pages/AuditLog';
import Settings from './pages/Settings';
import DriverRanking from './pages/DriverRanking';

export default function App() {
  const { user, loading } = useAuth();
  if (loading) return <div className="center-screen"><Loading /></div>;

  if (!user) {
    return (
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route path="*" element={<Navigate to="/login" replace />} />
      </Routes>
    );
  }

  return (
    <Routes>
      <Route element={<AppLayout />}>
        <Route path="/" element={<Overview />} />
        <Route path="/companies" element={<Companies />} />
        <Route path="/drivers" element={<Drivers />} />
        <Route path="/users" element={<Users />} />
        <Route path="/jobs" element={<Jobs />} />
        <Route path="/incidents" element={<Incidents />} />
        <Route path="/reports" element={<Reports />} />
        <Route path="/audit-log" element={<AuditLog />} />
        <Route path="/driver-ranking" element={<DriverRanking />} />
        <Route path="/settings" element={<Settings />} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}
