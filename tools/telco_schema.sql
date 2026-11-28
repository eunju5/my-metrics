-- telco.db 스키마. tools/build_telco_db.py 가 이 파일을 그대로 실행한다.
-- STRICT: 선언 타입과 다른 값이 들어오면 적재가 실패한다.
-- 날짜는 ISO 문자열 TEXT, 불리언은 INTEGER 0/1 (CSV의 true/false 를 변환), 빈 칸은 NULL.
-- 컬럼 순서는 CSV 헤더와 이름으로 맞춘다 (순서가 달라도 되지만 이름이 빠지거나 남으면 실패).

CREATE TABLE campaigns (
  campaign_id         TEXT    PRIMARY KEY,
  campaign_name       TEXT    NOT NULL,              -- 중복 14건 있음: UNIQUE 아님
  acquisition_channel TEXT    NOT NULL,
  objective           TEXT    NOT NULL,
  start_date          TEXT    NOT NULL CHECK (start_date = date(start_date)),
  end_date            TEXT    NOT NULL CHECK (end_date = date(end_date)),
  target_segment      TEXT    NOT NULL,
  total_budget        INTEGER NOT NULL CHECK (total_budget >= 0),
  CHECK (end_date >= start_date)
) STRICT;

CREATE TABLE ad_spend (
  campaign_id TEXT    NOT NULL REFERENCES campaigns (campaign_id),
  spend_date  TEXT    NOT NULL CHECK (spend_date = date(spend_date)),
  impressions INTEGER NOT NULL CHECK (impressions >= 0),
  clicks      INTEGER NOT NULL CHECK (clicks >= 0),
  spend       INTEGER NOT NULL CHECK (spend >= 0),
  PRIMARY KEY (campaign_id, spend_date)
) STRICT;

CREATE TABLE agents (
  agent_id         TEXT    PRIMARY KEY,
  team             TEXT    NOT NULL,
  hire_date        TEXT    NOT NULL CHECK (hire_date = date(hire_date)),
  job_satisfaction REAL    NOT NULL,
  burnout_score    REAL    NOT NULL,
  training_hours   REAL    NOT NULL CHECK (training_hours >= 0),
  is_resigned      INTEGER NOT NULL CHECK (is_resigned IN (0, 1))
) STRICT;

CREATE TABLE experiments (
  experiment_id      TEXT PRIMARY KEY,
  experiment_name    TEXT NOT NULL,
  hypothesis         TEXT NOT NULL,
  target_funnel_step TEXT NOT NULL,
  primary_metric     TEXT NOT NULL,
  guardrail_metric   TEXT NOT NULL,
  start_date         TEXT NOT NULL CHECK (start_date = date(start_date)),
  end_date           TEXT NOT NULL CHECK (end_date = date(end_date)),
  CHECK (end_date >= start_date)
) STRICT;

CREATE TABLE customers (
  customer_id         TEXT    PRIMARY KEY,
  customer_name       TEXT    NOT NULL,
  visitor_id          TEXT    UNIQUE,                  -- NULL: 2025년 이전 가입
  signup_date         TEXT    NOT NULL CHECK (signup_date = date(signup_date)),
  acquisition_channel TEXT    NOT NULL,
  campaign_id         TEXT    REFERENCES campaigns (campaign_id),  -- NULL: 2025년 이전 가입
  plan_type           TEXT    NOT NULL,
  monthly_fee         INTEGER NOT NULL CHECK (monthly_fee >= 0),
  age_group           TEXT    NOT NULL,
  region              TEXT    NOT NULL,
  device_os           TEXT    NOT NULL,
  is_churned          INTEGER NOT NULL CHECK (is_churned IN (0, 1)),
  churn_date          TEXT    CHECK (churn_date = date(churn_date)),  -- NULL: 해지 안 함
  CHECK ((visitor_id IS NULL) = (campaign_id IS NULL)),
  CHECK ((churn_date IS NOT NULL) = is_churned),
  CHECK (churn_date IS NULL OR churn_date >= signup_date)
) STRICT;

CREATE TABLE usage_monthly (
  customer_id     TEXT    NOT NULL REFERENCES customers (customer_id),
  year_month      TEXT    NOT NULL CHECK (year_month GLOB '[0-9][0-9][0-9][0-9]-[01][0-9]'),
  data_gb         REAL    NOT NULL CHECK (data_gb >= 0),
  voice_min       INTEGER NOT NULL CHECK (voice_min >= 0),
  sms_count       INTEGER NOT NULL CHECK (sms_count >= 0),
  billing_amount  INTEGER NOT NULL CHECK (billing_amount >= 0),
  app_login_count INTEGER NOT NULL CHECK (app_login_count >= 0),
  service_count   INTEGER NOT NULL CHECK (service_count >= 0),
  is_active       INTEGER NOT NULL CHECK (is_active IN (0, 1)),
  PRIMARY KEY (customer_id, year_month)
) STRICT;

CREATE TABLE support_tickets (
  ticket_id        TEXT    PRIMARY KEY,
  customer_id      TEXT    NOT NULL REFERENCES customers (customer_id),
  agent_id         TEXT    NOT NULL REFERENCES agents (agent_id),
  created_date     TEXT    NOT NULL CHECK (created_date = date(created_date)),
  contact_channel  TEXT    NOT NULL,
  ticket_category  TEXT    NOT NULL,
  duration_min     INTEGER NOT NULL CHECK (duration_min >= 0),
  resolution_hours REAL    NOT NULL CHECK (resolution_hours >= 0),
  status           TEXT    NOT NULL,
  is_recontact     INTEGER NOT NULL CHECK (is_recontact IN (0, 1)),
  UNIQUE (ticket_id, customer_id)        -- csat_survey 복합 FK의 대상이 되려고 필요
) STRICT;

CREATE TABLE csat_survey (
  survey_id   TEXT    PRIMARY KEY,
  ticket_id   TEXT    NOT NULL UNIQUE,  -- 문의 1건에 설문 최대 1건
  customer_id TEXT    NOT NULL,
  survey_date TEXT    NOT NULL CHECK (survey_date = date(survey_date)),
  csat        INTEGER NOT NULL CHECK (csat BETWEEN 1 AND 5),
  nps         INTEGER NOT NULL CHECK (nps BETWEEN 0 AND 10),
  comment     TEXT,                     -- NULL: 코멘트 안 남김
  FOREIGN KEY (ticket_id, customer_id) REFERENCES support_tickets (ticket_id, customer_id)
) STRICT;

CREATE TABLE voc (
  voc_id          TEXT PRIMARY KEY,     -- 'V000001' (7자). visitor_id 'V0000001'(8자)와 다른 대상
  customer_id     TEXT NOT NULL REFERENCES customers (customer_id),
  received_date   TEXT NOT NULL CHECK (received_date = date(received_date)),
  contact_channel TEXT NOT NULL,
  voc_type        TEXT NOT NULL,
  voc_category    TEXT NOT NULL,
  content         TEXT NOT NULL,
  sentiment       TEXT NOT NULL
) STRICT;

CREATE TABLE sessions (
  session_id          TEXT    PRIMARY KEY,
  visitor_id          TEXT    NOT NULL,                        -- 부모 테이블 없음 (FK 없음)
  session_date        TEXT    NOT NULL CHECK (session_date = date(session_date)),
  acquisition_channel TEXT    NOT NULL,
  campaign_id         TEXT    REFERENCES campaigns (campaign_id),  -- NULL: 캠페인 없이 유입
  device              TEXT    NOT NULL,
  is_first_visit      INTEGER NOT NULL CHECK (is_first_visit IN (0, 1)),
  duration_sec        INTEGER NOT NULL CHECK (duration_sec >= 0),
  UNIQUE (session_id, visitor_id)       -- funnel_events 복합 FK의 대상이 되려고 필요
) STRICT;

CREATE TABLE funnel_events (
  event_id        TEXT    PRIMARY KEY,
  visitor_id      TEXT    NOT NULL,
  session_id      TEXT    NOT NULL,
  event_timestamp TEXT    NOT NULL CHECK (event_timestamp = datetime(event_timestamp)),
  event_date      TEXT    NOT NULL CHECK (event_date = date(event_timestamp)),
  funnel_step     TEXT    NOT NULL,
  step_order      INTEGER NOT NULL CHECK (step_order BETWEEN 1 AND 6),
  FOREIGN KEY (session_id, visitor_id) REFERENCES sessions (session_id, visitor_id)
) STRICT;

CREATE TABLE experiment_assignments (
  experiment_id TEXT NOT NULL REFERENCES experiments (experiment_id),
  visitor_id    TEXT NOT NULL,                                 -- 부모 테이블 없음 (FK 없음)
  variant       TEXT NOT NULL CHECK (variant IN ('control', 'treatment')),
  assigned_at   TEXT NOT NULL CHECK (assigned_at = date(assigned_at)),
  PRIMARY KEY (experiment_id, visitor_id)
) STRICT;

-- SQLite는 FK 자식 컬럼에 인덱스를 자동으로 만들지 않는다. 조인 · FK 검사용.
CREATE INDEX ix_customers_campaign      ON customers (campaign_id);
CREATE INDEX ix_tickets_customer        ON support_tickets (customer_id);
CREATE INDEX ix_tickets_agent           ON support_tickets (agent_id);
CREATE INDEX ix_voc_customer            ON voc (customer_id);
CREATE INDEX ix_sessions_visitor        ON sessions (visitor_id);
CREATE INDEX ix_sessions_campaign       ON sessions (campaign_id);
CREATE INDEX ix_funnel_session_visitor  ON funnel_events (session_id, visitor_id);
CREATE INDEX ix_funnel_visitor          ON funnel_events (visitor_id);
CREATE INDEX ix_assign_visitor          ON experiment_assignments (visitor_id);
