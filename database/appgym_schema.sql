-- Appgym · database schema (PostgreSQL)
-- Based on the Figma screens and design canvas (December 2026).
-- Rev. 2026-12-28: English names; fixed coach code; 3D models and animations;
-- GDPR consent; at least one login method; numeric weekdays; indexes.

-- ===== Coaches and catalogs =====

CREATE TABLE coach (
  id             SMALLSERIAL PRIMARY KEY,
  code           VARCHAR(20)  NOT NULL UNIQUE,          -- fixed, used by the app: relaxed, intermediate, strength
  name           VARCHAR(40)  NOT NULL UNIQUE,          -- temporary: can change without touching the app
  style          VARCHAR(20)  NOT NULL CHECK (style IN ('relaxed','intermediate','strength')),
  color_primary  CHAR(7)      NOT NULL,                 -- #0B6438, #B4500A, #1E46B8
  color_accent   CHAR(7)      NOT NULL,                 -- #BFE3C8, #FFC56B, #A9C4FF
  color_soft     CHAR(7)      NOT NULL,
  color_background CHAR(7)    NOT NULL,
  specialty      TEXT         NOT NULL,
  tone           TEXT         NOT NULL,                 -- "Vamos con calma, a tu ritmo."
  image_url      TEXT         NOT NULL,                 -- 2D fallback image
  model_url      TEXT,                                  -- 3D character (.glb); null until it's made in Blender
  active         BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE TABLE goal (
  id        SERIAL PRIMARY KEY,
  coach_id  SMALLINT NOT NULL REFERENCES coach(id),     -- each coach offers its own goals
  name      VARCHAR(60) NOT NULL,                       -- Ganar fuerza, Ser más flexible...
  UNIQUE (coach_id, name)
);

CREATE TABLE discomfort (
  id         SERIAL PRIMARY KEY,
  name       VARCHAR(40) NOT NULL UNIQUE,               -- Espalda baja, Rodilla, Hombro...
  body_area  VARCHAR(30)                                -- to filter exercises that load that area
);

CREATE TABLE equipment (
  id        SERIAL PRIMARY KEY,
  name      VARCHAR(40) NOT NULL UNIQUE,                -- Esterilla, Mancuernas, Cinta, Bici...
  location  VARCHAR(10) NOT NULL CHECK (location IN ('home','gym','both'))
);

CREATE TABLE exercise (
  id            SERIAL PRIMARY KEY,
  name          VARCHAR(80) NOT NULL,                   -- Gato-vaca, Sentadilla goblet...
  description   TEXT,
  tip           TEXT,                                   -- tip shown in step-by-step mode
  image_url     TEXT NOT NULL,                          -- photo shown at the top of the list
  animation     VARCHAR(60),                            -- action name inside the .glb (ex_squat); null = show the photo
  type          VARCHAR(20) NOT NULL CHECK (type IN ('mobility','yoga','pilates','strength','hiit','cardio','stretching','breathing')),
  impact        VARCHAR(10) NOT NULL CHECK (impact IN ('low','medium','high')),
  load_area     VARCHAR(30),                            -- e.g. 'lower_back': avoided if there's discomfort there
  partner       BOOLEAN NOT NULL DEFAULT FALSE          -- partner exercises: hand-in-hand squat, high-five plank...
);

CREATE TABLE exercise_equipment (
  exercise_id   INT NOT NULL REFERENCES exercise(id) ON DELETE CASCADE,
  equipment_id  INT NOT NULL REFERENCES equipment(id),
  PRIMARY KEY (exercise_id, equipment_id)
);

-- A routine is a workout or a class: an ordered list of exercises.
CREATE TABLE routine (
  id            SERIAL PRIMARY KEY,
  coach_id      SMALLINT NOT NULL REFERENCES coach(id),
  title         VARCHAR(80) NOT NULL,                   -- MOVILIDAD Y YOGA SUAVE, PILATES CORE...
  is_class      BOOLEAN NOT NULL DEFAULT FALSE,         -- TRUE = shown on the Classes screen
  category      VARCHAR(20) NOT NULL,                   -- Yoga, Pilates, Fuerza, HIIT, Máquinas...
  level         VARCHAR(10) NOT NULL CHECK (level IN ('gentle','medium','intense')),
  location      VARCHAR(10) NOT NULL CHECK (location IN ('home','gym','both')),
  duration_min  SMALLINT NOT NULL,
  image_url     TEXT
);

CREATE TABLE routine_exercise (
  id                    SERIAL PRIMARY KEY,
  routine_id            INT NOT NULL REFERENCES routine(id) ON DELETE CASCADE,
  exercise_id           INT NOT NULL REFERENCES exercise(id),
  position              SMALLINT NOT NULL,
  block                 VARCHAR(30),                    -- Calentamiento, Bloque 1, Calma...
  rounds                SMALLINT DEFAULT 1,
  sets                  SMALLINT,
  reps                  SMALLINT,
  duration_sec          INT,                            -- 15 min on the bike = 900
  load_kg               NUMERIC(5,1),
  rest_sec              SMALLINT,
  gym_alternative_id    INT REFERENCES exercise(id),    -- walk at home -> treadmill at the gym
  UNIQUE (routine_id, position)
);

-- ===== User and profile =====

CREATE TABLE app_user (                               -- "user" is a reserved word in PostgreSQL
  id                    SERIAL PRIMARY KEY,
  first_name            VARCHAR(60) NOT NULL,
  last_name             VARCHAR(80),
  email                 VARCHAR(120) NOT NULL UNIQUE,
  password_hash         TEXT,                           -- null if she signs in with Google
  google_id             VARCHAR(64) UNIQUE,
  birth_date            DATE,
  height_cm             SMALLINT,
  level                 VARCHAR(12) CHECK (level IN ('beginner','intermediate','advanced')),
  current_coach_id      SMALLINT REFERENCES coach(id),  -- decides the app color
  training_location     VARCHAR(10) CHECK (training_location IN ('home','gym','both')),
  training_days         SMALLINT[],                     -- 1 = Monday ... 7 = Sunday, e.g. {1,2,3,5,6}
  time_slot             VARCHAR(10) CHECK (time_slot IN ('morning','midday','afternoon','night')),
  training_time         TIME,                           -- 19:00
  duration_min          SMALLINT,                       -- 45
  reminders_enabled     BOOLEAN NOT NULL DEFAULT TRUE,
  reminder_min_before   SMALLINT NOT NULL DEFAULT 30,
  health_consent_at     TIMESTAMPTZ,                    -- GDPR: when she agreed to store weight and discomforts
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (password_hash IS NOT NULL OR google_id IS NOT NULL)   -- at least one way to log in
);

CREATE TABLE weight_entry (
  id         SERIAL PRIMARY KEY,
  user_id    INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  date       DATE NOT NULL,
  weight_kg  NUMERIC(5,1) NOT NULL,                     -- 64.5 at the start, 62.0 now
  UNIQUE (user_id, date)
);

CREATE TABLE user_goal (
  id              SERIAL PRIMARY KEY,
  user_id         INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  goal_id         INT NOT NULL REFERENCES goal(id),
  target_weight_kg NUMERIC(5,1),                        -- 60 kg
  active          BOOLEAN NOT NULL DEFAULT TRUE,
  source          VARCHAR(10) NOT NULL DEFAULT 'user' CHECK (source IN ('user','coach')),
  since           DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE user_discomfort (
  user_id        INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  discomfort_id  INT NOT NULL REFERENCES discomfort(id),
  status         VARCHAR(12) NOT NULL DEFAULT 'active' CHECK (status IN ('active','improving','resolved')),
  note           TEXT,                                  -- "Se me carga la espalda baja..."
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, discomfort_id)
);

CREATE TABLE user_equipment (
  user_id       INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  equipment_id  INT NOT NULL REFERENCES equipment(id),
  PRIMARY KEY (user_id, equipment_id)
);

-- ===== Together =====

CREATE TABLE training_group (                          -- "group" is a reserved word in SQL
  id            SERIAL PRIMARY KEY,
  type          VARCHAR(8) NOT NULL CHECK (type IN ('pair','group')),
  name          VARCHAR(60),
  plan_mode     VARCHAR(14) NOT NULL CHECK (plan_mode IN ('pick','combine','custom')),
  created_by    INT NOT NULL REFERENCES app_user(id),
  invite_token  VARCHAR(40) UNIQUE,                     -- "Invite someone by link"
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE group_member (
  group_id  INT NOT NULL REFERENCES training_group(id) ON DELETE CASCADE,
  user_id   INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  status    VARCHAR(10) NOT NULL DEFAULT 'invited' CHECK (status IN ('invited','accepted','left')),
  PRIMARY KEY (group_id, user_id)
);

-- ===== Plan and activity =====

-- One plan per user and coach: when she changes coach, the old one is 'paused', never deleted.
-- A shared plan has group_id and is shared by its members.
CREATE TABLE plan (
  id             SERIAL PRIMARY KEY,
  user_id        INT REFERENCES app_user(id) ON DELETE CASCADE,       -- null for shared plans
  group_id       INT REFERENCES training_group(id) ON DELETE CASCADE,
  coach_id       SMALLINT NOT NULL REFERENCES coach(id),
  status         VARCHAR(10) NOT NULL DEFAULT 'active' CHECK (status IN ('active','paused','finished')),
  current_week   SMALLINT NOT NULL DEFAULT 1,
  total_weeks    SMALLINT NOT NULL DEFAULT 8,
  start_date     DATE NOT NULL DEFAULT CURRENT_DATE,
  CHECK ((user_id IS NULL) <> (group_id IS NULL))
);
CREATE UNIQUE INDEX one_active_plan_per_user ON plan(user_id) WHERE status = 'active';

CREATE TABLE plan_session (
  id          SERIAL PRIMARY KEY,
  plan_id     INT NOT NULL REFERENCES plan(id) ON DELETE CASCADE,
  date        DATE NOT NULL,
  routine_id  INT REFERENCES routine(id),               -- null = rest day
  location    VARCHAR(10) CHECK (location IN ('home','gym')),
  status      VARCHAR(10) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','done','skipped','rest')),
  edited      BOOLEAN NOT NULL DEFAULT FALSE,           -- the user changed it by hand
  UNIQUE (plan_id, date)
);

CREATE TABLE workout (
  id               SERIAL PRIMARY KEY,
  user_id          INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  coach_id         SMALLINT NOT NULL REFERENCES coach(id),    -- to color progress by coach
  plan_session_id  INT REFERENCES plan_session(id),
  routine_id       INT NOT NULL REFERENCES routine(id),       -- also standalone classes
  group_id         INT REFERENCES training_group(id),
  mode             VARCHAR(12) NOT NULL CHECK (mode IN ('list','step_by_step')),
  started_at       TIMESTAMPTZ NOT NULL,
  finished_at      TIMESTAMPTZ,
  minutes          SMALLINT,
  kcal             SMALLINT
);

CREATE TABLE workout_set (
  id            SERIAL PRIMARY KEY,
  workout_id    INT NOT NULL REFERENCES workout(id) ON DELETE CASCADE,
  exercise_id   INT NOT NULL REFERENCES exercise(id),
  set_number    SMALLINT NOT NULL,
  reps          SMALLINT,
  load_kg       NUMERIC(5,1),                           -- from 12 to 20 kg on squats
  duration_sec  INT
);

-- ===== Communication with the coach =====

CREATE TABLE message (
  id          BIGSERIAL PRIMARY KEY,
  user_id     INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  coach_id    SMALLINT NOT NULL REFERENCES coach(id),
  author      VARCHAR(7) NOT NULL CHECK (author IN ('user','coach')),
  text        TEXT NOT NULL,
  quick_hint  VARCHAR(30),                              -- quick chip: Más corto, Sin saltos...
  sent_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Changes the coach proposes (in the chat or on its own) that the user accepts or not.
CREATE TABLE proposed_change (
  id           SERIAL PRIMARY KEY,
  user_id      INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  coach_id     SMALLINT NOT NULL REFERENCES coach(id),
  message_id   BIGINT REFERENCES message(id),
  type         VARCHAR(12) NOT NULL CHECK (type IN ('goal','session','exercise','duration','level')),
  description  TEXT NOT NULL,                           -- "¿Subimos a nivel avanzado?"
  details      JSONB,                                   -- exactly what changes
  status       VARCHAR(10) NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','rejected','undone')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_at  TIMESTAMPTZ
);

-- Follow-up questions: "¿Qué tal la espalda esta semana?"
CREATE TABLE check_in (
  id        SERIAL PRIMARY KEY,
  user_id   INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  coach_id  SMALLINT NOT NULL REFERENCES coach(id),
  question  TEXT NOT NULL,
  answer    VARCHAR(20),                                -- better / same / worse
  date      DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE notification (
  id               BIGSERIAL PRIMARY KEY,
  user_id          INT NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  type             VARCHAR(20) NOT NULL CHECK (type IN ('workout_reminder','coach_message','group','weekly_summary','proposed_change')),
  plan_session_id  INT REFERENCES plan_session(id),
  scheduled_for    TIMESTAMPTZ NOT NULL,
  sent_at          TIMESTAMPTZ,
  read             BOOLEAN NOT NULL DEFAULT FALSE
);

-- ===== Indexes for the most frequent queries =====

CREATE INDEX idx_workout_user_date ON workout (user_id, started_at DESC);
CREATE INDEX idx_message_user_coach ON message (user_id, coach_id, sent_at DESC);
CREATE INDEX idx_notification_pending ON notification (scheduled_for) WHERE sent_at IS NULL;

-- ===== Sample data: the three coaches =====
-- Texts shown to the user (specialty, tone) stay in Spanish for now.

INSERT INTO coach (code, name, style, color_primary, color_accent, color_soft, color_background, specialty, tone, image_url) VALUES
 ('relaxed','Coach relajado','relaxed','#0B6438','#BFE3C8','#DCF2E2','#EEFDF2','Yoga, pilates, movilidad, respiración y paseos','Vamos con calma, a tu ritmo.','/img/coach-relaxed.png'),
 ('intermediate','Coach intermedio','intermediate','#B4500A','#FFC56B','#FFE7C2','#FFF7EC','Mancuernas, comba, bici, full body y yoga suave','Un poco de todo y a buen ritmo.','/img/coach-intermediate.png'),
 ('strength','Coach fuerza','strength','#1E46B8','#A9C4FF','#DCE6FF','#F2F6FF','Fuerza, pesas, máquinas y HIIT','Vamos a por fuerza.','/img/coach-strength.png');
