// Logged-in admin for the whole app
import { createContext, useContext, useEffect, useState } from 'react';
import { api, getToken, setToken } from '../api/client';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(Boolean(getToken()));

  useEffect(() => {
    if (!getToken()) return;
    api('/auth/me')
      .then((me) => (me.role === 'admin' ? setUser(me) : logout()))
      .catch(logout)
      .finally(() => setLoading(false));
  }, []);

  async function login(email, password) {
    const { token, user: u } = await api('/auth/login', { method: 'POST', body: { email, password } });
    if (u.role !== 'admin') throw new Error('Only administrators can use this dashboard');
    setToken(token);
    setUser(await api('/auth/me'));
  }

  function logout() {
    setToken(null);
    setUser(null);
  }

  return <AuthContext.Provider value={{ user, loading, login, logout }}>{children}</AuthContext.Provider>;
}

export const useAuth = () => useContext(AuthContext);
