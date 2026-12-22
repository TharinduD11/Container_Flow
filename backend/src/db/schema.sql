-- ContainerFlow database schema (PostgreSQL)
-- Tables follow the contextual report, section 4.4.2:
-- Users, Companies, Drivers, Documents, Trucks, Jobs, Job events,
-- Locations, Ratings, Incidents, Notifications, Audit log.

-- ---------- Enum types ----------
DO $$ BEGIN
  CREATE TYPE user_role        AS ENUM ('admin', 'manager', 'driver');
  CREATE TYPE approval_status  AS ENUM ('pending', 'under_review', 'info_requested', 'approved', 'rejected');
  CREATE TYPE document_type    AS ENUM ('driving_licence', 'port_entry_pass', 'experience_record', 'nic', 'truck_document',
                                        'company_registration', 'tax_document', 'pickup_document', 'other');
  CREATE TYPE document_status  AS ENUM ('to_review', 'accepted', 'rejected');
  CREATE TYPE truck_status     AS ENUM ('available', 'on_trip', 'maintenance');
  CREATE TYPE job_status       AS ENUM ('pending', 'assigned', 'accepted', 'on_the_way', 'picked_up',
                                        'delivered', 'completed', 'delayed', 'cancelled');
  CREATE TYPE incident_type    AS ENUM ('accident', 'breakdown', 'load_issue', 'delay', 'complaint', 'other');
  CREATE TYPE incident_status  AS ENUM ('open', 'in_progress', 'resolved');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- ---------- Companies (transport companies) ----------
CREATE TABLE IF NOT EXISTS companies (
  id                  SERIAL PRIMARY KEY,
  name                VARCHAR(150) NOT NULL,
  registration_number VARCHAR(60)  UNIQUE,
  address             TEXT,
  phone               VARCHAR(20),
  email               VARCHAR(150),
  status              approval_status NOT NULL DEFAULT 'pending',
  rejection_reason    TEXT,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Users (one row per login; role decides access) ----------
CREATE TABLE IF NOT EXISTS users (
  id            SERIAL PRIMARY KEY,
  full_name     VARCHAR(120) NOT NULL,
  email         VARCHAR(150) NOT NULL UNIQUE,
  phone         VARCHAR(20),
  nic_number    VARCHAR(20),
  password_hash TEXT NOT NULL,
  role          user_role NOT NULL,
  company_id    INT REFERENCES companies(id) ON DELETE SET NULL,  -- managers (and company drivers)
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  last_login_at TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Drivers (profile for users with role = driver) ----------
-- company_id NULL means an independent driver.
CREATE TABLE IF NOT EXISTS drivers (
  id                   SERIAL PRIMARY KEY,
  user_id              INT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  company_id           INT REFERENCES companies(id) ON DELETE SET NULL,
  licence_number       VARCHAR(40),
  licence_class        VARCHAR(20),          -- e.g. B, C, CE (heavy vehicle)
  experience_years     NUMERIC(4,1) NOT NULL DEFAULT 0,
  verification_status  approval_status NOT NULL DEFAULT 'pending',
  verification_note    TEXT,                 -- reason for rejection / info request
  verified_by          INT REFERENCES users(id),
  verified_at          TIMESTAMPTZ,
  is_available         BOOLEAN NOT NULL DEFAULT FALSE,
  last_latitude        NUMERIC(9,6),
  last_longitude       NUMERIC(9,6),
  created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Documents (driver or company paperwork, with expiry) ----------
CREATE TABLE IF NOT EXISTS documents (
  id            SERIAL PRIMARY KEY,
  driver_id     INT REFERENCES drivers(id)   ON DELETE CASCADE,
  company_id    INT REFERENCES companies(id) ON DELETE CASCADE,
  job_id        INT,                          -- pickup documents (FK added after jobs)
  type          document_type NOT NULL,
  file_path     TEXT NOT NULL,
  original_name VARCHAR(255),
  expiry_date   DATE,
  status        document_status NOT NULL DEFAULT 'to_review',
  reviewed_by   INT REFERENCES users(id),
  reviewed_at   TIMESTAMPTZ,
  uploaded_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (driver_id IS NOT NULL OR company_id IS NOT NULL OR job_id IS NOT NULL)
);

-- ---------- Trucks ----------
CREATE TABLE IF NOT EXISTS trucks (
  id                     SERIAL PRIMARY KEY,
  company_id             INT NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  plate_number           VARCHAR(20) NOT NULL UNIQUE,
  model                  VARCHAR(80),
  container_capacity_ft  SMALLINT NOT NULL DEFAULT 40 CHECK (container_capacity_ft IN (20, 40, 45)),
  required_licence_class VARCHAR(20) NOT NULL DEFAULT 'CE',
  status                 truck_status NOT NULL DEFAULT 'available',
  created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Transport jobs ----------
-- A job connects one company/manager, one driver and one truck.
CREATE TABLE IF NOT EXISTS jobs (
  id                  SERIAL PRIMARY KEY,
  job_code            VARCHAR(20) NOT NULL UNIQUE,      -- e.g. JOB-2026-009
  company_id          INT NOT NULL REFERENCES companies(id),
  manager_id          INT NOT NULL REFERENCES users(id),
  driver_id           INT REFERENCES drivers(id),
  truck_id            INT REFERENCES trucks(id),
  container_number    VARCHAR(20),
  container_size_ft   SMALLINT NOT NULL DEFAULT 40 CHECK (container_size_ft IN (20, 40, 45)),
  load_weight_kg      INT,
  cargo_description   TEXT,
  pickup_location     VARCHAR(150) NOT NULL,
  pickup_latitude     NUMERIC(9,6),
  pickup_longitude    NUMERIC(9,6),
  delivery_location   VARCHAR(150) NOT NULL,
  delivery_latitude   NUMERIC(9,6),
  delivery_longitude  NUMERIC(9,6),
  pickup_time         TIMESTAMPTZ NOT NULL,
  price_lkr           NUMERIC(12,2),
  notes               TEXT,
  status              job_status NOT NULL DEFAULT 'pending',
  seal_number         VARCHAR(40),
  receiver_name       VARCHAR(120),
  picked_up_at        TIMESTAMPTZ,
  delivered_at        TIMESTAMPTZ,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$ BEGIN
  ALTER TABLE documents ADD CONSTRAINT documents_job_fk FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- ---------- Job timeline (status history) ----------
CREATE TABLE IF NOT EXISTS job_events (
  id         SERIAL PRIMARY KEY,
  job_id     INT NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  status     job_status NOT NULL,
  note       TEXT,
  created_by INT REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Driver locations (recorded only during active jobs) ----------
CREATE TABLE IF NOT EXISTS locations (
  id          BIGSERIAL PRIMARY KEY,
  job_id      INT NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  driver_id   INT NOT NULL REFERENCES drivers(id) ON DELETE CASCADE,
  latitude    NUMERIC(9,6) NOT NULL,
  longitude   NUMERIC(9,6) NOT NULL,
  speed_kmh   NUMERIC(5,1),
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Ratings (manager rates driver after a completed job) ----------
CREATE TABLE IF NOT EXISTS ratings (
  id         SERIAL PRIMARY KEY,
  job_id     INT NOT NULL UNIQUE REFERENCES jobs(id) ON DELETE CASCADE,
  driver_id  INT NOT NULL REFERENCES drivers(id) ON DELETE CASCADE,
  manager_id INT NOT NULL REFERENCES users(id),
  score      SMALLINT NOT NULL CHECK (score BETWEEN 1 AND 5),
  comment    TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Incidents (emergency / delay / complaint reports) ----------
CREATE TABLE IF NOT EXISTS incidents (
  id          SERIAL PRIMARY KEY,
  job_id      INT REFERENCES jobs(id) ON DELETE SET NULL,
  reported_by INT NOT NULL REFERENCES users(id),
  type        incident_type NOT NULL,
  description TEXT,
  latitude    NUMERIC(9,6),
  longitude   NUMERIC(9,6),
  status      incident_status NOT NULL DEFAULT 'open',
  resolved_by INT REFERENCES users(id),
  resolved_at TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Notifications ----------
CREATE TABLE IF NOT EXISTS notifications (
  id         SERIAL PRIMARY KEY,
  user_id    INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title      VARCHAR(150) NOT NULL,
  body       TEXT,
  type       VARCHAR(30) NOT NULL DEFAULT 'general',  -- job, emergency, document_expiry, verification
  is_read    BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Audit log (who did what) ----------
CREATE TABLE IF NOT EXISTS audit_log (
  id          BIGSERIAL PRIMARY KEY,
  user_id     INT REFERENCES users(id) ON DELETE SET NULL,
  action      VARCHAR(80) NOT NULL,
  target_type VARCHAR(30),
  target_id   INT,
  target_label VARCHAR(150),
  details     JSONB,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Recommendation settings (one row: the admin's AHP comparisons) ----------
CREATE TABLE IF NOT EXISTS recommendation_settings (
  id                SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  comparisons       JSONB NOT NULL,          -- {"distance:rating": 2, ...} Saaty 1–9 scale
  weights           JSONB NOT NULL,          -- {"distance": 0.33, ...} calculated by AHP
  consistency_ratio NUMERIC(6,4) NOT NULL,
  updated_by        INT REFERENCES users(id) ON DELETE SET NULL,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Columns added after the first release ----------
ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_path       TEXT;         -- profile photo file in /uploads
ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_updated_at TIMESTAMPTZ;

-- ---------- Indexes ----------
CREATE INDEX IF NOT EXISTS idx_users_role            ON users(role);
CREATE INDEX IF NOT EXISTS idx_drivers_status        ON drivers(verification_status);
CREATE INDEX IF NOT EXISTS idx_documents_driver      ON documents(driver_id);
CREATE INDEX IF NOT EXISTS idx_documents_expiry      ON documents(expiry_date);
CREATE INDEX IF NOT EXISTS idx_jobs_status           ON jobs(status);
CREATE INDEX IF NOT EXISTS idx_jobs_company          ON jobs(company_id);
CREATE INDEX IF NOT EXISTS idx_jobs_driver           ON jobs(driver_id);
CREATE INDEX IF NOT EXISTS idx_job_events_job        ON job_events(job_id);
CREATE INDEX IF NOT EXISTS idx_locations_job_time    ON locations(job_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_status      ON incidents(status);
CREATE INDEX IF NOT EXISTS idx_notifications_user    ON notifications(user_id, is_read);
CREATE INDEX IF NOT EXISTS idx_audit_created         ON audit_log(created_at DESC);
