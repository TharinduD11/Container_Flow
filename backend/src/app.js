// Express app: middleware + routes
const express = require('express');
const cors = require('cors');

const app = express();

app.use(cors({ origin: process.env.CORS_ORIGIN ? process.env.CORS_ORIGIN.split(',') : true }));
app.use(express.json({ limit: '1mb' }));

app.get('/api/health', (req, res) => res.json({ status: 'ok', time: new Date().toISOString() }));

app.use('/api/auth', require('./routes/auth.routes'));
app.use('/api/dashboard', require('./routes/dashboard.routes'));
app.use('/api/companies', require('./routes/companies.routes'));
app.use('/api/drivers', require('./routes/drivers.routes'));
app.use('/api/users', require('./routes/users.routes'));
app.use('/api/jobs', require('./routes/jobs.routes'));
app.use('/api/trucks', require('./routes/trucks.routes'));
app.use('/api/documents', require('./routes/documents.routes'));
app.use('/api/incidents', require('./routes/incidents.routes'));
app.use('/api/notifications', require('./routes/notifications.routes'));
app.use('/api/audit-log', require('./routes/audit.routes'));
app.use('/api/recommendation-settings', require('./routes/recommendation.routes'));

// 404 for unknown API routes
app.use((req, res) => res.status(404).json({ error: 'Route not found' }));

// Central error handler (Express 5 forwards async errors here)
app.use((err, req, res, next) => {
  if (err.code === '23505') return res.status(409).json({ error: 'A record with this value already exists' });
  if (err.code === '22P02') return res.status(400).json({ error: 'Invalid value in request' });
  if (err.code === 'LIMIT_FILE_SIZE') return res.status(400).json({ error: 'File is larger than 5 MB' });
  const status = err.status || 500;
  if (status === 500) console.error(err);
  res.status(status).json({ error: status === 500 ? 'Internal server error' : err.message });
});

module.exports = app;
