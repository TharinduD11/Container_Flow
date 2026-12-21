// HTTP client for the ContainerFlow backend (JWT stored in localStorage)
const TOKEN_KEY = 'cf_admin_token';

export const getToken = () => localStorage.getItem(TOKEN_KEY);
export const setToken = (token) => (token ? localStorage.setItem(TOKEN_KEY, token) : localStorage.removeItem(TOKEN_KEY));

export async function api(path, { method = 'GET', body } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  const token = getToken();
  if (token) headers.Authorization = `Bearer ${token}`;

  let res;
  try {
    res = await fetch(`/api${path}`, { method, headers, body: body ? JSON.stringify(body) : undefined });
  } catch {
    throw new Error('Cannot reach the server. Is the backend running?');
  }
  const data = await res.json().catch(() => ({}));

  if (res.status === 401 && token) {
    setToken(null);
    window.location.href = '/login';
  }
  if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);

  // Let the layout know data changed (refreshes sidebar counters)
  if (method !== 'GET') window.dispatchEvent(new Event('cf:changed'));
  return data;
}

// Opens a protected document in a new tab (the token cannot be sent with a plain link)
export async function openDocument(id) {
  const res = await fetch(`/api/documents/${id}/file`, { headers: { Authorization: `Bearer ${getToken()}` } });
  if (!res.ok) throw new Error('Could not open the document');
  window.open(URL.createObjectURL(await res.blob()), '_blank');
}
