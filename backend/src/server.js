// Starts the API after checking the database connection
const app = require('./app');
const { pool } = require('./config/db');

const PORT = Number(process.env.PORT || 5050);

if (!process.env.JWT_SECRET) {
  console.error('JWT_SECRET is missing in .env');
  process.exit(1);
}

pool.query('SELECT 1')
  .then(() => {
    console.log(`Connected to PostgreSQL database "${process.env.DB_NAME}"`);
    app.listen(PORT, '0.0.0.0', (err) => {
      if (err) {
        console.error(`Could not start on port ${PORT}:`, err.message);
        process.exit(1);
      }
      console.log(`ContainerFlow API running on http://localhost:${PORT}`);
    });
  })
  .catch((err) => {
    console.error('Could not connect to PostgreSQL:', err.message);
    process.exit(1);
  });
