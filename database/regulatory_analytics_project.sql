-- Regulatory Submission Tracking & Publishing Analytics (RSTPAS)
-- PostgreSQL 14+
-- Synthetic training data only. No real company, product, authority, or submission records.
-- Run: createdb regulatory_analytics
-- Then: psql -d regulatory_analytics -f regulatory_analytics_project.sql
--
-- This script is repeatable: it drops and recreates the project schema.

DROP SCHEMA IF EXISTS regops CASCADE;
CREATE SCHEMA regops;
SET search_path TO regops, public;

-- 1. Reference tables
CREATE TABLE products (
    product_id       INTEGER PRIMARY KEY,
    product_code     VARCHAR(30) UNIQUE NOT NULL,
    product_name     VARCHAR(150) NOT NULL,
    therapeutic_area VARCHAR(80) NOT NULL,
    product_type     VARCHAR(40) NOT NULL
);

CREATE TABLE authorities (
    authority_id   INTEGER PRIMARY KEY,
    authority_code VARCHAR(20) UNIQUE NOT NULL,
    authority_name VARCHAR(100) NOT NULL,
    region         VARCHAR(50) NOT NULL
);

CREATE TABLE publishers (
    publisher_id     INTEGER PRIMARY KEY,
    publisher_name   VARCHAR(100) NOT NULL,
    team             VARCHAR(60) NOT NULL,
    experience_years INTEGER NOT NULL CHECK (experience_years BETWEEN 0 AND 40)
);

-- 2. Submission master: one row per regulatory submission project/request
CREATE TABLE submissions (
    submission_id       BIGINT PRIMARY KEY,
    submission_ref      VARCHAR(40) UNIQUE NOT NULL,
    product_id          INTEGER NOT NULL REFERENCES products(product_id),
    authority_id        INTEGER NOT NULL REFERENCES authorities(authority_id),
    lead_publisher_id   INTEGER REFERENCES publishers(publisher_id),
    submission_type     VARCHAR(40) NOT NULL,
    application_number  VARCHAR(50),
    eSubmission_format  VARCHAR(20) NOT NULL DEFAULT 'eCTD',
    current_status      VARCHAR(30) NOT NULL,
    received_date       DATE NOT NULL,
    target_date         DATE NOT NULL,
    submitted_date      DATE,
    created_at          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (target_date >= received_date),
    CHECK (submitted_date IS NULL OR submitted_date >= received_date),
    CHECK (current_status IN
       ('New','In Progress','QC','Publishing','Validation','Ready to Submit',
        'Submitted','Acknowledged','On Hold','Cancelled'))
);

-- 3. eCTD sequence history: one submission can have multiple sequences
CREATE TABLE ectd_sequences (
    sequence_id       BIGINT PRIMARY KEY,
    submission_id     BIGINT NOT NULL REFERENCES submissions(submission_id) ON DELETE CASCADE,
    sequence_number   INTEGER NOT NULL CHECK (sequence_number >= 0),
    sequence_type     VARCHAR(30) NOT NULL,
    lifecycle_operation VARCHAR(30) NOT NULL,
    sequence_status   VARCHAR(30) NOT NULL,
    planned_date      DATE,
    published_date    DATE,
    transmitted_date  DATE,
    acknowledgement_date DATE,
    publishing_tool   VARCHAR(80),
    UNIQUE (submission_id, sequence_number),
    CHECK (sequence_status IN
       ('Planned','In Progress','Published','Validated','Transmitted','Acknowledged','Cancelled'))
);

-- 4. Validation history: multiple attempts per sequence
CREATE TABLE validation_attempts (
    validation_id       BIGINT PRIMARY KEY,
    sequence_id         BIGINT NOT NULL REFERENCES ectd_sequences(sequence_id) ON DELETE CASCADE,
    attempt_number      INTEGER NOT NULL CHECK (attempt_number > 0),
    validation_date     TIMESTAMP NOT NULL,
    validation_tool     VARCHAR(100) NOT NULL,
    validation_profile  VARCHAR(80) NOT NULL,
    validation_result   VARCHAR(20) NOT NULL,
    error_count         INTEGER NOT NULL DEFAULT 0 CHECK (error_count >= 0),
    warning_count       INTEGER NOT NULL DEFAULT 0 CHECK (warning_count >= 0),
    UNIQUE (sequence_id, attempt_number),
    CHECK (validation_result IN ('Passed','Failed','Passed with Warnings'))
);

-- 5. Publishing work queue: multiple tasks per sequence
CREATE TABLE publishing_tasks (
    task_id          BIGINT PRIMARY KEY,
    sequence_id      BIGINT NOT NULL REFERENCES ectd_sequences(sequence_id) ON DELETE CASCADE,
    assigned_to      INTEGER REFERENCES publishers(publisher_id),
    task_name        VARCHAR(80) NOT NULL,
    task_status      VARCHAR(20) NOT NULL,
    priority         VARCHAR(10) NOT NULL,
    start_date       DATE,
    due_date         DATE,
    completion_date  DATE,
    started_at       TIMESTAMP,
    completed_at     TIMESTAMP,
    rework_count     INTEGER NOT NULL DEFAULT 0 CHECK (rework_count >= 0),
    CHECK (task_status IN ('Not Started','In Progress','Blocked','Completed','Cancelled')),
    CHECK (priority IN ('Low','Medium','High','Critical')),
    CHECK (completion_date IS NULL OR start_date IS NULL OR completion_date >= start_date),
    CHECK (completed_at IS NULL OR started_at IS NULL OR completed_at >= started_at)
);

-- 6. Workflow event log: auditable milestones and status transitions
CREATE TABLE workflow_events (
    event_id       BIGINT PRIMARY KEY,
    submission_id  BIGINT NOT NULL REFERENCES submissions(submission_id) ON DELETE CASCADE,
    sequence_id    BIGINT REFERENCES ectd_sequences(sequence_id) ON DELETE CASCADE,
    event_type     VARCHAR(50) NOT NULL,
    event_date     TIMESTAMP NOT NULL,
    event_status   VARCHAR(30),
    event_notes    VARCHAR(250)
);

CREATE TABLE dataset_info (
    as_of_date DATE NOT NULL
);

CREATE TABLE validation_error_codes (
    error_code  TEXT PRIMARY KEY,
    category    TEXT NOT NULL,
    description TEXT NOT NULL
);

CREATE TABLE validation_errors (
    error_id      BIGINT PRIMARY KEY,
    validation_id BIGINT NOT NULL REFERENCES validation_attempts(validation_id) ON DELETE CASCADE,
    error_code    TEXT NOT NULL REFERENCES validation_error_codes(error_code)
);
CREATE INDEX idx_validation_errors_validation ON validation_errors(validation_id);

-- Useful indexes
CREATE INDEX idx_submissions_received ON submissions(received_date);
CREATE INDEX idx_submissions_status ON submissions(current_status);
CREATE INDEX idx_submissions_authority ON submissions(authority_id);
CREATE INDEX idx_sequences_submission ON ectd_sequences(submission_id);
CREATE INDEX idx_validation_sequence_date ON validation_attempts(sequence_id, validation_date);
CREATE INDEX idx_tasks_status_due ON publishing_tasks(task_status, due_date);
CREATE INDEX idx_events_submission_date ON workflow_events(submission_id, event_date);

-- 7. Reference data
INSERT INTO products VALUES
(1,'PRD-001','Product Aster','Oncology','Biologic'),
(2,'PRD-002','Product Borealis','Cardiology','Small Molecule'),
(3,'PRD-003','Product Cygnus','Immunology','Biologic'),
(4,'PRD-004','Product Delta','Neurology','Small Molecule'),
(5,'PRD-005','Product Equinox','Oncology','Biologic'),
(6,'PRD-006','Product Fjord','Rare Disease','Biologic'),
(7,'PRD-007','Product Gemini','Respiratory','Small Molecule'),
(8,'PRD-008','Product Helios','Endocrinology','Biologic'),
(9,'PRD-009','Product Indigo','Dermatology','Small Molecule'),
(10,'PRD-010','Product Juniper','Infectious Disease','Vaccine');

INSERT INTO authorities VALUES
(1,'FDA','US Food and Drug Administration','North America'),
(2,'EMA','European Medicines Agency','Europe'),
(3,'HC','Health Canada','North America'),
(4,'MHRA','Medicines and Healthcare products Regulatory Agency','United Kingdom'),
(5,'TGA','Therapeutic Goods Administration','Australia'),
(6,'HSA','Health Sciences Authority','Asia Pacific'),
(7,'CDSCO','Central Drugs Standard Control Organisation','India'),
(8,'SAHPRA','South African Health Products Regulatory Authority','Africa'),
(9,'SFDA','Saudi Food and Drug Authority','Middle East'),
(10,'ANVISA','Brazilian Health Regulatory Agency','Latin America');

INSERT INTO publishers
SELECT g,
       'Publisher ' || LPAD(g::text,2,'0'),
       (ARRAY['US Publishing','EU Publishing','Global Publishing','APAC Publishing','Emerging Markets'])[((g-1)%5)+1],
       1 + ((g*3)%12)
FROM generate_series(1,20) AS g;


-- Reporting date of the synthetic dataset. Nothing has "happened" after it.
INSERT INTO dataset_info VALUES (DATE '2026-09-30');

-- Repeatable pseudo-random number in [0,1) from a text key, so every load
-- produces identical data.
CREATE FUNCTION rnd(key TEXT) RETURNS DOUBLE PRECISION
LANGUAGE sql IMMUTABLE AS
$$ SELECT (('x' || substr(md5(key), 1, 7))::bit(28)::int) / 268435456.0 $$;

-- Working time is Monday to Friday, 09:00 to 17:00. Public holidays are not
-- modelled. This counts the working minutes from Monday 2001-01-01 to ts, so the
-- difference of two results is the working time between two timestamps.
CREATE FUNCTION working_minutes(ts TIMESTAMP) RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS
$$ SELECT ((d / 7) * 5 + LEAST(d % 7, 5)) * 480
          + CASE WHEN d % 7 < 5
                 THEN LEAST(GREATEST(FLOOR(EXTRACT(EPOCH FROM ts::time) / 60)::int - 540, 0), 480)
                 ELSE 0 END
   FROM (SELECT ts::date - DATE '2001-01-01' AS d) x $$;

-- The reverse: the timestamp at a working-minute count. A count on a day boundary
-- is 17:00 when it ends a piece of work and 09:00 next working day when it starts one.
CREATE FUNCTION working_time(m BIGINT, is_end BOOLEAN) RETURNS TIMESTAMP
LANGUAGE sql IMMUTABLE AS
$$ SELECT DATE '2001-01-01' + ((day / 5) * 7 + day % 5)::int
          + TIME '09:00' + (m - day * 480) * INTERVAL '1 minute'
   FROM (SELECT (m - is_end::int) / 480 AS day) x $$;

-- 8. Plan 3,000 submission projects received from January 2022. Submission types follow the authority and
--    product type: IND, NDA, BLA and Supplement are used only for FDA.
CREATE TEMP TABLE plan_sub AS
SELECT b.*,
       b.received_date + (14 + floor(rnd('target' || n) * 14))::int AS target_date,
       -- Only recent work sits on hold; older stalled projects would be closed.
       CASE WHEN rnd('stop' || n) < 0.03 THEN 'Cancelled'
            WHEN rnd('stop' || n) < 0.12 AND received_date > DATE '2026-05-31' THEN 'On Hold' END AS stopped
FROM (
    SELECT g.n, p.product_id, 1 + ((g.n*3)%10) AS authority_id,
           1 + ((g.n*11)%20) AS lead_publisher_id,
           CASE
             WHEN 1 + ((g.n*3)%10) = 1 THEN
               CASE WHEN rnd('type' || g.n) < 0.15 THEN 'IND'
                    WHEN rnd('type' || g.n) < 0.35 THEN
                         CASE WHEN p.product_type = 'Small Molecule' THEN 'NDA' ELSE 'BLA' END
                    WHEN rnd('type' || g.n) < 0.75 THEN 'Supplement'
                    ELSE 'Response' END
             ELSE
               CASE WHEN rnd('type' || g.n) < 0.20 THEN 'MAA'
                    WHEN rnd('type' || g.n) < 0.60 THEN 'Variation'
                    WHEN rnd('type' || g.n) < 0.72 THEN 'Renewal'
                    ELSE 'Response' END
           END AS submission_type,
           DATE '2022-01-01' + floor(rnd('received' || g.n) * 1734)::int AS received_date
    FROM generate_series(1,3000) AS g(n)
    JOIN products p ON p.product_id = 1 + ((g.n*7)%10)
) b;

-- 9. Plan 1-4 sequences per submission (7,500 records) as full timelines:
--    start, publish, validate, transmit, acknowledge.
CREATE TEMP TABLE plan_seq AS
WITH base AS (
    SELECT s.n AS submission_id, s.n*10 + q.seq AS sequence_id, q.seq,
           s.stopped, s.authority_id, s.lead_publisher_id,
           s.received_date + q.seq*35 + floor(rnd('start' || (s.n*10 + q.seq)) * 3)::int AS planned_date
    FROM plan_sub s
    CROSS JOIN LATERAL generate_series(0, (s.n%4)::int) AS q(seq)
), built AS (
    SELECT b.*,
           b.planned_date
             + (4 + floor(rnd('turn' || b.sequence_id) * 9)
                  + floor(rnd('turn2' || b.sequence_id) * 5)
                  + CASE WHEN b.authority_id IN (1,2) THEN 2 ELSE 0 END
                  + CASE WHEN b.seq = 0 THEN 2 ELSE 0 END)::int AS publish_on,
           -- First-attempt failure is likelier for initial sequences, FDA/EMA
           -- and less experienced lead publishers.
           rnd('fail' || b.sequence_id) <
             0.10 + CASE WHEN b.seq = 0 THEN 0.12 ELSE 0 END
                  + CASE WHEN b.authority_id IN (1,2) THEN 0.06 ELSE 0 END
                  + (12 - p.experience_years) * 0.012 AS first_fails
    FROM base b
    JOIN publishers p ON p.publisher_id = b.lead_publisher_id
), validated AS (
    SELECT *,
           publish_on + CASE WHEN first_fails
             THEN 1 + floor(rnd('fix' || sequence_id) * 3)::int ELSE 0 END AS valid_on
    FROM built
), sent AS (
    SELECT *, valid_on + floor(rnd('send' || sequence_id) * 3)::int AS send_on
    FROM validated
)
SELECT *, send_on + 1 + floor(rnd('ack' || sequence_id) * 3)::int AS ack_on
FROM sent;

-- Stopped work never gets past drafting.
UPDATE plan_seq SET publish_on = NULL, valid_on = NULL, send_on = NULL, ack_on = NULL
WHERE stopped IS NOT NULL;

INSERT INTO submissions (
    submission_id, submission_ref, product_id, authority_id, lead_publisher_id,
    submission_type, application_number, eSubmission_format, current_status,
    received_date, target_date, submitted_date
)
SELECT
    s.n, 'REG-' || TO_CHAR(s.n,'FM000000'), s.product_id, s.authority_id, s.lead_publisher_id,
    s.submission_type, 'APP-' || (100000 + s.n)::text,
    CASE WHEN s.n%18=0 THEN 'NeeS' ELSE 'eCTD' END,
    CASE
      WHEN s.stopped IS NOT NULL THEN s.stopped
      WHEN q.ack_on <= d.as_of_date THEN 'Acknowledged'
      WHEN q.send_on <= d.as_of_date THEN 'Submitted'
      WHEN q.valid_on <= d.as_of_date THEN 'Ready to Submit'
      WHEN q.publish_on <= d.as_of_date THEN 'Validation'
      WHEN q.publish_on - d.as_of_date <= 4 THEN 'Publishing'
      WHEN q.publish_on - d.as_of_date <= 8 THEN 'QC'
      WHEN q.planned_date <= d.as_of_date THEN 'In Progress'
      ELSE 'New'
    END,
    s.received_date, s.target_date,
    CASE WHEN q.send_on <= d.as_of_date THEN q.send_on END
FROM plan_sub s
JOIN plan_seq q ON q.submission_id = s.n AND q.seq = 0
CROSS JOIN dataset_info d;

INSERT INTO ectd_sequences (
    sequence_id, submission_id, sequence_number, sequence_type,
    lifecycle_operation, sequence_status, planned_date, published_date,
    transmitted_date, acknowledgement_date, publishing_tool
)
SELECT
    q.sequence_id, q.submission_id, q.seq,
    (ARRAY['Initial','Amendment','Response','Supplement'])[q.seq+1],
    (ARRAY['New','Replace','Append','Delete/Replace'])[q.seq+1],
    CASE
      WHEN q.stopped = 'Cancelled' THEN 'Cancelled'
      WHEN q.ack_on <= d.as_of_date THEN 'Acknowledged'
      WHEN q.send_on <= d.as_of_date THEN 'Transmitted'
      WHEN q.valid_on <= d.as_of_date THEN 'Validated'
      WHEN q.publish_on <= d.as_of_date THEN 'Published'
      WHEN q.planned_date <= d.as_of_date THEN 'In Progress'
      ELSE 'Planned'
    END,
    q.planned_date,
    CASE WHEN q.publish_on <= d.as_of_date THEN q.publish_on END,
    CASE WHEN q.send_on <= d.as_of_date THEN q.send_on END,
    CASE WHEN q.ack_on <= d.as_of_date THEN q.ack_on END,
    CASE WHEN rnd('pubtool' || q.sequence_id) < 0.5 THEN 'Lorenz DocuBridge' ELSE 'Publishing Tool X' END
FROM plan_seq q
CROSS JOIN dataset_info d;

-- 10. Validation attempts for published sequences. A failed first attempt is
--     repeated after a fix. The tool is assigned independently of the outcome.
INSERT INTO validation_attempts (
    validation_id, sequence_id, attempt_number, validation_date,
    validation_tool, validation_profile, validation_result, error_count, warning_count
)
SELECT
    q.sequence_id*10 + a.attempt_no,
    q.sequence_id,
    a.attempt_no,
    (CASE WHEN a.attempt_no = 1 THEN q.publish_on ELSE q.valid_on END)::timestamp,
    CASE WHEN rnd('valtool' || q.sequence_id) < 0.6 THEN 'Lorenz eValidator' ELSE 'Validator Suite Y' END,
    CASE q.authority_id WHEN 1 THEN 'FDA eCTD' WHEN 2 THEN 'EU eCTD'
         WHEN 3 THEN 'Health Canada eCTD' ELSE 'Regional eCTD' END,
    CASE WHEN a.attempt_no = 1 AND q.first_fails THEN 'Failed'
         WHEN rnd('warn' || q.sequence_id) < 0.12 THEN 'Passed with Warnings'
         ELSE 'Passed' END,
    CASE WHEN a.attempt_no = 1 AND q.first_fails
         THEN 1 + floor(rnd('errors' || q.sequence_id) * 7)::int ELSE 0 END,
    floor(rnd('warnings' || q.sequence_id || '-' || a.attempt_no) * 4)::int
FROM plan_seq q
CROSS JOIN dataset_info d
CROSS JOIN LATERAL generate_series(1, CASE WHEN q.first_fails THEN 2 ELSE 1 END) AS a(attempt_no)
WHERE (CASE WHEN a.attempt_no = 1 THEN q.publish_on ELSE q.valid_on END) <= d.as_of_date;

-- 10b. One row per validation error. Codes are invented (SYN-...) and are not
--      any authority's validation criteria. Their frequencies are designed in.
INSERT INTO validation_error_codes VALUES
    ('SYN-001', 'Navigation',     'Broken hyperlink or bookmark'),
    ('SYN-002', 'PDF',            'PDF version or readability problem'),
    ('SYN-003', 'XML',            'Invalid XML backbone'),
    ('SYN-004', 'Content',        'Required document missing'),
    ('SYN-005', 'File structure', 'File name or path rule broken'),
    ('SYN-006', 'Integrity',      'Checksum mismatch'),
    ('SYN-007', 'Lifecycle',      'Wrong lifecycle operation');

INSERT INTO validation_errors (error_id, validation_id, error_code)
SELECT va.validation_id*10 + e.k, va.validation_id,
       CASE WHEN r.x < 0.30 THEN 'SYN-001' WHEN r.x < 0.50 THEN 'SYN-002'
            WHEN r.x < 0.65 THEN 'SYN-003' WHEN r.x < 0.77 THEN 'SYN-004'
            WHEN r.x < 0.87 THEN 'SYN-005' WHEN r.x < 0.94 THEN 'SYN-006'
            ELSE 'SYN-007' END
FROM validation_attempts va
CROSS JOIN LATERAL generate_series(1, va.error_count) AS e(k)
CROSS JOIN LATERAL (SELECT rnd('code' || va.validation_id || '-' || e.k) AS x) r;

-- 11. Seven tasks per sequence, run one after another in the working time from
--     the planned date to the publish date. Each task gets an equal slot: it
--     first waits for handover, then is worked until the slot ends. Waits are
--     longer before Publishing and Technical QC, and shorter for Critical work.
--     Due dates assume a 10-day plan, so slower sequences finish tasks late.
--     Rework is likelier for XML/hyperlink work and less experienced assignees,
--     and only exists on tasks that have started.
INSERT INTO publishing_tasks (
    task_id, sequence_id, assigned_to, task_name, task_status, priority,
    start_date, due_date, completion_date, started_at, completed_at, rework_count
)
WITH task AS (
    SELECT q.sequence_id, q.stopped, t.task_no,
           1 + ((q.sequence_id+t.task_no)%20) AS assigned_to,
           (ARRAY['Document QC','Hyperlink QC','PDF Processing','XML Backbone','Publishing','Technical QC','Submission Package QC'])[t.task_no] AS task_name,
           CASE WHEN rnd('prio' || q.sequence_id) < 0.08 THEN 'Critical'
                WHEN rnd('prio' || q.sequence_id) < 0.28 THEN 'High'
                WHEN rnd('prio' || q.sequence_id) < 0.65 THEN 'Medium' ELSE 'Low' END AS priority,
           -- Working minutes at the start and end of the planned-to-published window.
           working_minutes(q.planned_date::timestamp) AS window_start,
           working_minutes(COALESCE(q.publish_on, q.planned_date + 10) + TIME '17:00') AS window_end,
           q.planned_date + CEIL(t.task_no * 10 / 7.0)::int AS due
    FROM plan_seq q
    CROSS JOIN generate_series(1,7) AS t(task_no)
), timed AS (
    SELECT task.*,
           -- Share of the slot spent waiting before work starts.
           (0.05 + 0.35 * rnd('wait' || sequence_id || '-' || task_no)
              + CASE WHEN task_name IN ('Publishing','Technical QC') THEN 0.25 ELSE 0 END)
           * CASE WHEN priority = 'Critical' THEN 0.5 ELSE 1 END AS wait_share
    FROM task
), stamped AS (
    SELECT timed.*,
           working_time(window_start + FLOOR((window_end - window_start)
                          * (task_no - 1 + wait_share) / 7)::bigint, FALSE) AS begins_at,
           working_time(window_start + (window_end - window_start) * task_no / 7, TRUE) AS ends_at
    FROM timed
), state AS (
    SELECT stamped.*,
           begins_at::date AS begins,
           ends_at::date AS ends,
           CASE
             WHEN stopped = 'Cancelled' THEN 'Cancelled'
             -- A held sequence is stuck at its first task.
             WHEN stopped = 'On Hold' AND task_no = 1 AND begins_at::date <= d.as_of_date THEN 'Blocked'
             WHEN stopped = 'On Hold' THEN 'Not Started'
             WHEN ends_at::date <= d.as_of_date THEN 'Completed'
             WHEN begins_at::date <= d.as_of_date THEN
               CASE WHEN rnd('block' || sequence_id || '-' || task_no) < 0.10 THEN 'Blocked' ELSE 'In Progress' END
             ELSE 'Not Started'
           END AS status
    FROM stamped CROSS JOIN dataset_info d
)
SELECT
    s.sequence_id*10 + s.task_no, s.sequence_id, s.assigned_to, s.task_name, s.status, s.priority,
    CASE WHEN s.status IN ('Completed','In Progress','Blocked') THEN s.begins END,
    s.due,
    CASE WHEN s.status = 'Completed' THEN s.ends END,
    CASE WHEN s.status IN ('Completed','In Progress','Blocked') THEN s.begins_at END,
    CASE WHEN s.status = 'Completed' THEN s.ends_at END,
    CASE WHEN s.status IN ('Completed','In Progress','Blocked')
          AND rnd('rework' || s.sequence_id || '-' || s.task_no) <
              0.04 + (12 - p.experience_years) * 0.018
              + CASE WHEN s.task_name IN ('XML Backbone','Hyperlink QC') THEN 0.15 ELSE 0 END
         THEN 1 + (rnd('rework2' || s.sequence_id || '-' || s.task_no) < 0.2)::int ELSE 0 END
FROM state s
JOIN publishers p ON p.publisher_id = s.assigned_to;

-- 12. Workflow milestones, recorded only when they have happened.
INSERT INTO workflow_events (
    event_id, submission_id, sequence_id, event_type, event_date, event_status, event_notes
)
SELECT
    q.sequence_id*10 + ev.event_no, q.submission_id, q.sequence_id, ev.event_type,
    ev.event_on::timestamp, es.sequence_status, 'Synthetic training milestone'
FROM plan_seq q
JOIN ectd_sequences es ON es.sequence_id = q.sequence_id
CROSS JOIN dataset_info d
CROSS JOIN LATERAL (VALUES
    (1, 'Request Received', q.planned_date),
    (2, 'Publishing Started', q.planned_date),
    (3, 'Published', q.publish_on),
    (4, 'Validation Completed', q.valid_on),
    (5, 'Transmitted', q.send_on),
    (6, 'Acknowledged', q.ack_on)
) AS ev(event_no, event_type, event_on)
WHERE ev.event_on <= d.as_of_date;

DROP TABLE plan_sub, plan_seq;

-- 13. Analytical views
CREATE VIEW v_submission_overview AS
SELECT s.submission_id, s.submission_ref, p.product_name,
       a.authority_name, a.region, pub.publisher_name,
       s.submission_type, s.eSubmission_format, s.current_status,
       s.received_date, s.target_date, s.submitted_date,
       CASE WHEN s.submitted_date IS NOT NULL
            THEN s.submitted_date-s.received_date END AS intake_to_submission_days,
       CASE WHEN s.submitted_date IS NOT NULL AND s.submitted_date<=s.target_date
            THEN 'On Time'
            WHEN s.submitted_date IS NOT NULL THEN 'Late'
            WHEN s.target_date<CURRENT_DATE THEN 'Overdue'
            ELSE 'Within Target' END AS timeliness
FROM submissions s
JOIN products p ON p.product_id=s.product_id
JOIN authorities a ON a.authority_id=s.authority_id
LEFT JOIN publishers pub ON pub.publisher_id=s.lead_publisher_id;

CREATE VIEW v_first_pass_validation AS
WITH ranked AS (
    SELECT va.*,
           ROW_NUMBER() OVER (PARTITION BY sequence_id ORDER BY attempt_number) AS rn
    FROM validation_attempts va
)
SELECT sequence_id, validation_result, error_count, warning_count
FROM ranked WHERE rn=1;

CREATE VIEW v_publishing_task_performance AS
SELECT pt.task_name, pt.task_status, pub.publisher_name,
       COUNT(*) AS task_count,
       ROUND(AVG(pt.rework_count)::numeric,2) AS avg_rework
FROM publishing_tasks pt
LEFT JOIN publishers pub ON pub.publisher_id=pt.assigned_to
GROUP BY pt.task_name, pt.task_status, pub.publisher_name;

-- 14. Starter KPI queries
-- A. Submission volume by authority
-- SELECT authority_name, COUNT(*) FROM v_submission_overview GROUP BY authority_name ORDER BY 2 DESC;

-- B. Monthly submissions received
-- SELECT DATE_TRUNC('month', received_date)::date AS month, COUNT(*)
-- FROM submissions GROUP BY 1 ORDER BY 1;

-- C. First-attempt validation pass rate by authority
-- SELECT a.authority_name,
--        ROUND(100.0*COUNT(*) FILTER (WHERE fp.validation_result IN ('Passed','Passed with Warnings'))
--        / NULLIF(COUNT(*),0),2) AS first_pass_pct
-- FROM v_first_pass_validation fp
-- JOIN ectd_sequences es USING(sequence_id)
-- JOIN submissions s USING(submission_id)
-- JOIN authorities a USING(authority_id)
-- GROUP BY a.authority_name ORDER BY 2 DESC;

-- D. Average publishing turnaround by authority (sequence-level)
-- SELECT a.authority_name,
--        ROUND(AVG(es.published_date-es.planned_date)::numeric,2) AS avg_days_from_plan_to_publish
-- FROM ectd_sequences es JOIN submissions s USING(submission_id)
-- JOIN authorities a USING(authority_id)
-- WHERE es.published_date IS NOT NULL GROUP BY a.authority_name;

-- E. Open/overdue tasks
-- SELECT task_name, priority, COUNT(*) AS open_tasks
-- FROM publishing_tasks
-- WHERE task_status IN ('Not Started','In Progress','Blocked')
--   AND due_date < CURRENT_DATE
-- GROUP BY task_name, priority ORDER BY open_tasks DESC;

-- 15. Advanced SQL interview / portfolio questions (25)
-- 1. Find the five authorities with the highest number of submissions.
-- 2. Calculate month-over-month submission intake growth using LAG().
-- 3. Calculate first-attempt validation pass rate by authority and submission type.
-- 4. Identify sequences that failed validation on attempt 1 but passed on a later attempt.
-- 5. Calculate average number of validation attempts per sequence.
-- 6. Find publishers with the highest number of currently active submissions.
-- 7. Rank publishers by completed task volume within each team using DENSE_RANK().
-- 8. Calculate median publishing task duration using PERCENTILE_CONT().
-- 9. Find tasks completed after their due date and calculate days late.
-- 10. Calculate submission timeliness percentage by authority.
-- 11. Find products with the largest number of overdue submissions.
-- 12. Calculate rework rate by publishing task type.
-- 13. Find sequences with no validation record.
-- 14. Find submissions with a sequence-number gap in their eCTD lifecycle.
-- 15. Identify duplicate or out-of-order workflow milestones.
-- 16. Calculate workload distribution and each publisher's share of open tasks.
-- 17. Find the longest-running open submission using CURRENT_DATE.
-- 18. Calculate rolling 3-month submission volume using a window frame.
-- 19. Compare validation error counts between validation tools.
-- 20. Find the most common validation profile and its pass rate.
-- 21. Calculate average time from request receipt to publishing start.
-- 22. Calculate average time from publishing completion to transmission.
-- 23. Find submissions acknowledged within a chosen number of days after transmission.
-- 24. Create a CTE that classifies submissions as On Track, At Risk, or Overdue.
-- 25. Build a single executive KPI query combining volume, timeliness, validation quality, and open workload.

-- End of project setup.
