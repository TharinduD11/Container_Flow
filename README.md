# ContainerFlow — Smart Container Transportation Management System

Final year project (BSc Computer Science, 2541535).

| Part | Tech | Folder | Status |
|---|---|---|---|
| REST API + database | Node.js, Express 5, PostgreSQL | `backend/` | Done (step 1) |
| Admin dashboard | React.js (web, Vite) | `admin-dashboard/` | Done (step 2) |
| Mobile app (managers, drivers) | Flutter | `mobile_app/` | Next (step 3) |
| Driver recommendation (AHP) | Python | `recommendation-service/` | Later |

## Backend — run locally

```bash
cd backend
npm install
npm run db:init     # create tables in PostgreSQL
npm run db:seed     # reset the database and create the admin account
npm run dev         # API on http://localhost:5050
```

Settings are in `backend/.env` (copy from `.env.example`). The admin login is set by
`ADMIN_EMAIL` and `ADMIN_PASSWORD`. Companies, drivers and jobs are not seeded: they come
from the mobile app once it is built, so the dashboard starts empty.

pgAdmin 4: add a server with host `localhost`, port `5432`, user = `DB_USER` from `.env`,
then open database `container_transport_db`.

## Admin dashboard — run locally

Start the backend first (above), then in a second terminal:

```bash
cd admin-dashboard
npm install
npm run dev         # http://localhost:3000 (calls /api through the Vite proxy to port 5050)
```

Log in with the admin account (`ADMIN_EMAIL` / `ADMIN_PASSWORD` in `backend/.env`).

**Pages:** Overview (stats, 7-day trend, jobs by status), Companies, Driver verification,
Users (add admins, enable/disable), Transport jobs (progress timeline), Incidents, Reports (charts + CSV export), Audit log (CSV export), Driver ranking (AHP weights for the driver recommendation), Settings (change password).

## Project structure

```
ContainerFlow/
├── backend/                     Node.js + Express REST API
│   ├── src/
│   │   ├── config/db.js         PostgreSQL connection pool
│   │   ├── db/                  schema.sql, init.js, seed.js
│   │   ├── middleware/          auth (JWT + roles), file upload
│   │   ├── routes/              one file per resource (auth, jobs, drivers, …)
│   │   ├── utils/helpers.js     errors, audit log, notifications, paging
│   │   ├── app.js               express app + routes
│   │   └── server.js            starts the API
│   └── uploads/                 uploaded documents
└── admin-dashboard/             React (Vite) admin web app
    └── src/
        ├── api/client.js        fetch wrapper (JWT)
        ├── context/             AuthContext (logged-in admin)
        ├── hooks/useApi.js      data loading with auto refresh
        ├── utils/format.js      dates, money, CSV export
        ├── components/
        │   ├── layout/          AppLayout, Sidebar, Topbar
        │   └── common/          Badge, Card, Dialog, Toast, StatCard, ReviewActions
        ├── pages/               one file per page
        └── styles/global.css
```

## API overview (all under `/api`, JWT in `Authorization: Bearer <token>`)

| Area | Endpoints | Roles |
|---|---|---|
| Auth | `POST /auth/register`, `POST /auth/login`, `GET /auth/me`, `PATCH /auth/me` (name, phone), `PATCH /auth/password`, `PUT`/`DELETE /auth/me/photo`, `GET /auth/photo/:userId` | public / any |
| Dashboard | `GET /dashboard/overview`, `/dashboard/reports`, `/dashboard/search?q=` | admin |
| Companies | `GET /companies`, `GET /companies/:id`, `PATCH /companies/:id/status` | admin (list: all) |
| Drivers | `GET /drivers`, `GET /drivers/:id`, `PATCH /drivers/:id/verification`, `PATCH /drivers/me/availability` | admin, manager, driver |
| Users | `GET /users`, `POST /users` (admins), `PATCH /users/:id/active` | admin |
| Jobs | `GET /jobs`, `GET /jobs/live` (manager), `GET /jobs/:id`, `GET /jobs/:id/recommendations` (manager, ranked drivers), `POST /jobs/:id/location` (driver), `POST /jobs`, `PATCH /jobs/:id/assign`, `PATCH /jobs/:id/status`, `PUT /jobs/:id/rating` (manager rates the driver) | by role |
| Notifications | `GET /notifications`, `PATCH /notifications/read` | any |
| Trucks | `GET /trucks`, `POST /trucks`, `PATCH /trucks/:id` | admin, manager |
| Documents | `POST /documents` (multipart), `GET /documents/:id/file`, `PATCH /documents/:id/status` | by role |
| Incidents | `GET /incidents`, `POST /incidents`, `PATCH /incidents/:id/status` | by role |
| Audit log | `GET /audit-log` | admin |
| Driver ranking | `GET /recommendation-settings`, `POST /recommendation-settings/preview`, `PUT /recommendation-settings` | admin (manager can read) |

## Phone notifications (mobile app)

The mobile app shows new notifications as iOS banners with sound (`lib/services/phone_alerts.dart`,
package `flutter_local_notifications`). While the app is open or was used recently it checks
`GET /notifications` every 20 seconds and when it comes back to the front. Tapping a banner opens
the right screen: drivers go to Jobs or Alerts, and managers go to Incidents (emergencies) or Jobs.
These are local notifications, so no paid Apple developer account or Firebase project is needed.
The limit: after iOS fully stops the app, new alerts are shown the next time it is opened.
