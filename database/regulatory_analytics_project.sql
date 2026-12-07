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
    rework_count     INTEGER NOT NULL DEFAULT 0 CHECK (rework_count >= 0),
    CHECK (task_status IN ('Not Started','In Progress','Blocked','Completed','Cancelled')),
    CHECK (priority IN ('Low','Medium','High','Critical')),
    CHECK (completion_date IS NULL OR start_date IS NULL OR completion_date >= start_date)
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

-- 8. Generate 700 synthetic submission projects across 2024-2026
INSERT INTO submissions (
    submission_id, submission_ref, product_id, authority_id, lead_publisher_id,
    submission_type, application_number, eSubmission_format, current_status,
    received_date, target_date, submitted_date
)
SELECT
    n,
    'REG-' || TO_CHAR(n,'FM000000'),
    1 + ((n*7)%10),
    1 + ((n*3)%10),
    1 + ((n*11)%20),
    (ARRAY['IND','NDA','BLA','MAA','Variation','Supplement','Renewal','Response'])[((n*5)%8)+1],
    'APP-' || (100000 + n)::text,
    CASE WHEN n%18=0 THEN 'NeeS' ELSE 'eCTD' END,
    CASE
      WHEN n%23=0 THEN 'On Hold'
      WHEN n%29=0 THEN 'Cancelled'
      WHEN n%7=0 THEN 'Acknowledged'
      WHEN n%5=0 THEN 'Submitted'
      WHEN n%4=0 THEN 'Validation'
      WHEN n%3=0 THEN 'Publishing'
      WHEN n%2=0 THEN 'QC'
      ELSE 'In Progress'
    END,
    DATE '2024-01-01' + ((n*13)%1000)::INTEGER,
    DATE '2024-01-01' + ((n*13)%1000)::INTEGER + (10 + (n%22))::INTEGER,
    CASE
      WHEN n%7=0 OR n%5=0
      THEN DATE '2024-01-01' + ((n*13)%1000)::INTEGER + (5 + (n%18))::INTEGER
      ELSE NULL
    END
FROM generate_series(1,700) AS n;

-- 9. Generate 1-4 sequences per submission (about 1,400 records)
INSERT INTO ectd_sequences (
    sequence_id, submission_id, sequence_number, sequence_type,
    lifecycle_operation, sequence_status, planned_date, published_date,
    transmitted_date, acknowledgement_date, publishing_tool
)
SELECT
    s.submission_id*10 + q.seq,
    s.submission_id,
    q.seq,
    CASE WHEN q.seq=0 THEN 'Initial' WHEN q.seq=1 THEN 'Amendment'
         WHEN q.seq=2 THEN 'Response' ELSE 'Supplement' END,
    CASE WHEN q.seq=0 THEN 'New' WHEN q.seq=1 THEN 'Replace'
         WHEN q.seq=2 THEN 'Append' ELSE 'Delete/Replace' END,
    CASE
      WHEN s.current_status='Acknowledged' AND q.seq=0 THEN 'Acknowledged'
      WHEN s.current_status='Submitted' AND q.seq=0 THEN 'Transmitted'
      WHEN s.current_status IN ('Publishing','Validation') AND q.seq=0 THEN 'In Progress'
      WHEN q.seq=0 THEN 'Published'
      ELSE 'Planned'
    END,
    s.received_date + (q.seq*30)::INTEGER,
    CASE WHEN q.seq=0 AND s.current_status NOT IN ('New','In Progress','QC','On Hold','Cancelled')
         THEN s.received_date + 5 + (s.submission_id%9)::INTEGER ELSE NULL END,
    CASE WHEN q.seq=0 AND s.submitted_date IS NOT NULL THEN s.submitted_date ELSE NULL END,
    CASE WHEN q.seq=0 AND s.current_status='Acknowledged'
         THEN s.submitted_date + 2 ELSE NULL END,
    CASE WHEN s.submission_id%2=0 THEN 'Lorenz DocuBridge' ELSE 'Publishing Tool X' END
FROM submissions s
CROSS JOIN LATERAL generate_series(0, (s.submission_id%4)) AS q(seq);

-- 10. Generate validation attempts. Some sequences have repeat attempts.
INSERT INTO validation_attempts (
    validation_id, sequence_id, attempt_number, validation_date,
    validation_tool, validation_profile, validation_result, error_count, warning_count
)
SELECT
    es.sequence_id*10 + a.attempt_no,
    es.sequence_id,
    a.attempt_no,
    (COALESCE(es.published_date, es.planned_date) + (a.attempt_no*2))::timestamp,
    CASE WHEN es.sequence_id%2=0 THEN 'Lorenz eValidator' ELSE 'Validator Suite Y' END,
    CASE
      WHEN s.authority_id=1 THEN 'FDA eCTD'
      WHEN s.authority_id=2 THEN 'EU eCTD'
      WHEN s.authority_id=3 THEN 'Health Canada eCTD'
      ELSE 'Regional eCTD'
    END,
    CASE
      WHEN a.attempt_no=1 AND es.sequence_id%6=0 THEN 'Failed'
      WHEN es.sequence_id%13=0 THEN 'Passed with Warnings'
      ELSE 'Passed'
    END,
    CASE WHEN a.attempt_no=1 AND es.sequence_id%6=0 THEN 1+(es.sequence_id%7) ELSE 0 END,
    es.sequence_id%4
FROM ectd_sequences es
JOIN submissions s ON s.submission_id=es.submission_id
CROSS JOIN LATERAL generate_series(1, CASE WHEN es.sequence_id%6=0 THEN 2 ELSE 1 END) AS a(attempt_no)
WHERE es.sequence_number=0 OR es.sequence_id%3=0;

-- 11. Generate task workflow for each sequence
INSERT INTO publishing_tasks (
    task_id, sequence_id, assigned_to, task_name, task_status, priority,
    start_date, due_date, completion_date, rework_count
)
SELECT
    es.sequence_id*10 + t.task_no,
    es.sequence_id,
    1 + ((es.sequence_id+t.task_no)%20),
    (ARRAY['Document QC','Hyperlink QC','PDF Processing','XML Backbone','Publishing','Technical QC','Submission Package QC'])[((t.task_no-1)%7)+1],
    CASE
      WHEN es.sequence_status IN ('Acknowledged','Transmitted','Validated') THEN 'Completed'
      WHEN t.task_no=1 AND es.sequence_id%5<>0 THEN 'Completed'
      WHEN es.sequence_id%11=0 THEN 'Blocked'
      WHEN es.sequence_id%4=0 THEN 'In Progress'
      ELSE 'Not Started'
    END,
    CASE WHEN es.sequence_id%17=0 THEN 'Critical'
         WHEN es.sequence_id%5=0 THEN 'High'
         WHEN es.sequence_id%3=0 THEN 'Medium' ELSE 'Low' END,
    es.planned_date,
    es.planned_date + (2+t.task_no)::INTEGER,
    CASE WHEN es.sequence_status IN ('Acknowledged','Transmitted','Validated')
              OR (t.task_no=1 AND es.sequence_id%5<>0)
         THEN es.planned_date + t.task_no ELSE NULL END,
    CASE WHEN es.sequence_id%19=0 THEN 2 WHEN es.sequence_id%7=0 THEN 1 ELSE 0 END
FROM ectd_sequences es
CROSS JOIN generate_series(1,7) AS t(task_no);

-- 12. Generate workflow milestones
INSERT INTO workflow_events (
    event_id, submission_id, sequence_id, event_type, event_date, event_status, event_notes
)
SELECT
    es.sequence_id*10 + ev.event_no,
    es.submission_id,
    es.sequence_id,
    (ARRAY['Request Received','Publishing Started','Published','Validation Completed','Transmitted','Acknowledged']) [ev.event_no],
    (es.planned_date + (ev.event_no*2))::timestamp,
    es.sequence_status,
    'Synthetic training milestone'
FROM ectd_sequences es
CROSS JOIN generate_series(1,6) AS ev(event_no)
WHERE ev.event_no <= CASE
    WHEN es.sequence_status='Acknowledged' THEN 6
    WHEN es.sequence_status='Transmitted' THEN 5
    WHEN es.sequence_status='Validated' THEN 4
    WHEN es.sequence_status='Published' THEN 3
    WHEN es.sequence_status='In Progress' THEN 2
    ELSE 1 END;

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
