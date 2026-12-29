-- Operational analytics views. Run after regulatory_analytics_project.sql.
-- Synthetic training data only.
--
-- Reporting date: the views use dataset_info.as_of_date, not CURRENT_DATE,
-- so the same data always gives the same numbers.
SET search_path TO regops, public;

CREATE OR REPLACE VIEW v_as_of AS
SELECT as_of_date FROM dataset_info;

CREATE OR REPLACE VIEW v_monthly_intake AS
WITH monthly AS (
    SELECT DATE_TRUNC('month', received_date)::date AS month, COUNT(*) AS intake
    FROM submissions GROUP BY 1
)
SELECT month, intake,
       ROUND(AVG(intake) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1)
           AS rolling_3_month_avg
FROM monthly;

CREATE OR REPLACE VIEW v_submission_status AS
SELECT current_status, COUNT(*) AS submissions,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_pct
FROM submissions GROUP BY current_status;

CREATE OR REPLACE VIEW v_first_pass_by_month AS
SELECT DATE_TRUNC('month', validation_date)::date AS month,
       COUNT(*) AS first_attempts,
       ROUND(100.0 * COUNT(*) FILTER (WHERE validation_result <> 'Failed') / COUNT(*), 1)
           AS first_pass_pct
FROM validation_attempts
WHERE attempt_number = 1
GROUP BY 1;

CREATE OR REPLACE VIEW v_turnaround_by_authority AS
SELECT a.authority_code,
       COUNT(*) AS published_sequences,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY es.published_date - es.planned_date) AS median_days,
       PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY es.published_date - es.planned_date) AS p90_days
FROM ectd_sequences es
JOIN submissions s USING (submission_id)
JOIN authorities a USING (authority_id)
WHERE es.published_date IS NOT NULL AND es.planned_date IS NOT NULL
GROUP BY a.authority_code;

CREATE OR REPLACE VIEW v_open_task_ageing AS
WITH open_tasks AS (
    SELECT v.as_of_date - t.due_date AS days_overdue
    FROM publishing_tasks t CROSS JOIN v_as_of v
    WHERE t.task_status IN ('Not Started', 'In Progress', 'Blocked')
), bucketed AS (
    SELECT CASE WHEN days_overdue <= 0 THEN 1
                WHEN days_overdue <= 30 THEN 2
                WHEN days_overdue <= 90 THEN 3
                WHEN days_overdue <= 365 THEN 4
                ELSE 5 END AS bucket_order
    FROM open_tasks
)
SELECT bucket_order,
       (ARRAY['Not yet due','1-30 days','31-90 days','91-365 days','Over 1 year'])[bucket_order] AS age_bucket,
       COUNT(*) AS open_tasks
FROM bucketed GROUP BY bucket_order;

CREATE OR REPLACE VIEW v_authority_scorecard AS
WITH subs AS (
    SELECT authority_id,
           COUNT(*) AS submissions,
           ROUND(100.0 * COUNT(*) FILTER (WHERE current_status IN ('Submitted','Acknowledged')
                                            AND submitted_date <= target_date)
                 / NULLIF(COUNT(*) FILTER (WHERE current_status IN ('Submitted','Acknowledged')), 0), 1)
               AS on_time_pct
    FROM submissions GROUP BY authority_id
), val AS (
    SELECT s.authority_id,
           ROUND(100.0 * COUNT(*) FILTER (WHERE va.validation_result <> 'Failed') / COUNT(*), 1)
               AS first_pass_pct
    FROM validation_attempts va
    JOIN ectd_sequences es USING (sequence_id)
    JOIN submissions s USING (submission_id)
    WHERE va.attempt_number = 1
    GROUP BY s.authority_id
)
SELECT a.authority_code, subs.submissions, subs.on_time_pct, val.first_pass_pct
FROM authorities a
JOIN subs USING (authority_id)
LEFT JOIN val USING (authority_id);

CREATE OR REPLACE VIEW v_rework_by_task AS
SELECT task_name,
       COUNT(*) AS started_tasks,
       ROUND(100.0 * COUNT(*) FILTER (WHERE rework_count > 0) / COUNT(*), 1) AS rework_pct
FROM publishing_tasks
WHERE task_status IN ('Completed', 'In Progress', 'Blocked')
GROUP BY task_name;

CREATE OR REPLACE VIEW v_error_pareto AS
SELECT c.error_code, c.category, c.description, COUNT(*) AS errors,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_pct,
       ROUND(100.0 * SUM(COUNT(*)) OVER (ORDER BY COUNT(*) DESC, c.error_code)
             / SUM(COUNT(*)) OVER (), 1) AS cumulative_pct
FROM validation_errors e
JOIN validation_error_codes c USING (error_code)
GROUP BY c.error_code, c.category, c.description;

-- One row per handover: a started task and the completed task before it in the
-- same sequence. Task ids are sequence_id*10 + step, so task_id - 1 is the
-- previous step. wait_hours counts working time only (Monday to Friday, 09:00 to
-- 17:00); calendar_hours includes nights and weekends.
CREATE OR REPLACE VIEW v_handover AS
SELECT t.sequence_id, t.task_id, (t.task_id % 10)::int AS step_order,
       p.task_name AS from_task, t.task_name AS to_task, t.priority,
       p.completed_at AS handed_over_at, t.started_at AS picked_up_at,
       (working_minutes(t.started_at) - working_minutes(p.completed_at)) / 60.0 AS wait_hours,
       EXTRACT(EPOCH FROM t.started_at - p.completed_at) / 3600.0 AS calendar_hours
FROM publishing_tasks t
JOIN publishing_tasks p ON p.sequence_id = t.sequence_id AND p.task_id = t.task_id - 1
WHERE t.started_at IS NOT NULL AND p.completed_at IS NOT NULL;

CREATE OR REPLACE VIEW v_handover_by_step AS
SELECT step_order, from_task, to_task, COUNT(*) AS handovers,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY wait_hours)::numeric, 1) AS median_hours,
       ROUND(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY wait_hours)::numeric, 1) AS p90_hours,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY calendar_hours)::numeric, 1)
           AS median_calendar_hours
FROM v_handover
GROUP BY step_order, from_task, to_task;

-- Data-quality checks. Every check is a rule that must be zero; CI fails otherwise.
CREATE OR REPLACE VIEW v_data_quality AS
SELECT 'DQ01' AS check_id, 'rule' AS kind, 'Sequence numbers not contiguous from 0' AS description,
       (SELECT COUNT(*) FROM (SELECT submission_id FROM ectd_sequences GROUP BY submission_id
          HAVING MIN(sequence_number) <> 0 OR MAX(sequence_number) <> COUNT(*) - 1) x) AS violations
UNION ALL
SELECT 'DQ02', 'rule', 'Validation attempt numbers not contiguous from 1',
       (SELECT COUNT(*) FROM (SELECT sequence_id FROM validation_attempts GROUP BY sequence_id
          HAVING MIN(attempt_number) <> 1 OR MAX(attempt_number) <> COUNT(*)) x)
UNION ALL
SELECT 'DQ03', 'rule', 'Transmitted before published',
       (SELECT COUNT(*) FROM ectd_sequences WHERE transmitted_date < published_date)
UNION ALL
SELECT 'DQ04', 'rule', 'Acknowledged before transmitted, or without transmission',
       (SELECT COUNT(*) FROM ectd_sequences WHERE acknowledgement_date IS NOT NULL
          AND (transmitted_date IS NULL OR acknowledgement_date < transmitted_date))
UNION ALL
SELECT 'DQ05', 'rule', 'Workflow events out of chronological order',
       (SELECT COUNT(*) FROM (SELECT event_date < LAG(event_date) OVER
          (PARTITION BY sequence_id ORDER BY event_id) AS bad FROM workflow_events) x WHERE bad)
UNION ALL
SELECT 'DQ06', 'rule', 'Submitted/Acknowledged submission without submitted date',
       (SELECT COUNT(*) FROM submissions WHERE current_status IN ('Submitted','Acknowledged')
          AND submitted_date IS NULL)
UNION ALL
SELECT 'DQ07', 'rule', 'Status Published but no published date',
       (SELECT COUNT(*) FROM ectd_sequences WHERE sequence_status = 'Published' AND published_date IS NULL)
UNION ALL
SELECT 'DQ08', 'rule', 'Status In Progress but already has a published date',
       (SELECT COUNT(*) FROM ectd_sequences WHERE sequence_status = 'In Progress' AND published_date IS NOT NULL)
UNION ALL
SELECT 'DQ09', 'rule', 'Transmitted with no published date',
       (SELECT COUNT(*) FROM ectd_sequences WHERE transmitted_date IS NOT NULL AND published_date IS NULL)
UNION ALL
SELECT 'DQ10', 'rule', 'On Hold/Cancelled submission with a submitted date',
       (SELECT COUNT(*) FROM submissions WHERE current_status IN ('On Hold','Cancelled')
          AND submitted_date IS NOT NULL)
UNION ALL
SELECT 'DQ11', 'rule', 'Validation attempt dated after transmission',
       (SELECT COUNT(*) FROM validation_attempts va JOIN ectd_sequences es USING (sequence_id)
          WHERE va.validation_date::date > es.transmitted_date)
UNION ALL
SELECT 'DQ12', 'rule', 'Validation attempt dated after the reporting date',
       (SELECT COUNT(*) FROM validation_attempts
          WHERE validation_date::date > (SELECT as_of_date FROM v_as_of))
UNION ALL
SELECT 'DQ13', 'rule', 'Milestone or completion dated after the reporting date',
       (SELECT COUNT(*) FROM workflow_events, v_as_of WHERE event_date::date > as_of_date)
     + (SELECT COUNT(*) FROM publishing_tasks, v_as_of WHERE completion_date > as_of_date)
UNION ALL
SELECT 'DQ14', 'rule', 'Task completed after its sequence was published',
       (SELECT COUNT(*) FROM publishing_tasks t JOIN ectd_sequences es USING (sequence_id)
          WHERE t.completion_date > es.published_date)
UNION ALL
SELECT 'DQ15', 'rule', 'Error rows disagree with the attempt error count',
       (SELECT COUNT(*) FROM validation_attempts va
          WHERE va.error_count <> (SELECT COUNT(*) FROM validation_errors e
                                   WHERE e.validation_id = va.validation_id))
UNION ALL
SELECT 'DQ16', 'rule', 'Task timestamps disagree with task dates',
       (SELECT COUNT(*) FROM publishing_tasks
          WHERE started_at::date IS DISTINCT FROM start_date
             OR completed_at::date IS DISTINCT FROM completion_date)
UNION ALL
SELECT 'DQ17', 'rule', 'Task started before the previous task was completed',
       (SELECT COUNT(*) FROM publishing_tasks t
          JOIN publishing_tasks p ON p.sequence_id = t.sequence_id AND p.task_id = t.task_id - 1
          WHERE t.started_at IS NOT NULL
            AND (p.completed_at IS NULL OR t.started_at < p.completed_at))
UNION ALL
SELECT 'DQ18', 'rule', 'Task timestamp outside working time',
       (SELECT COUNT(*) FROM publishing_tasks t
          CROSS JOIN LATERAL (VALUES (t.started_at), (t.completed_at)) AS x(ts)
          WHERE EXTRACT(ISODOW FROM x.ts) > 5 OR x.ts::time NOT BETWEEN '09:00' AND '17:00');
