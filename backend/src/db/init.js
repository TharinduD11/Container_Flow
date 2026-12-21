// Creates all tables: npm run db:init
const fs = require('fs');
const path = require('path');
const { pool } = require('../config/db');

(async () => {
  const sql = fs.readFileSync(path.join(__dirname, 'schema.sql'), 'utf8');
  await pool.query(sql);
  console.log('Database schema created / up to date.');
  await pool.end();
})().catch((err) => {
  console.error('Schema failed:', err.message);
  process.exit(1);
});
