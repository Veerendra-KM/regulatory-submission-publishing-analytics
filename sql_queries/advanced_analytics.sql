-- Advanced regulatory publishing analytics
SET search_path TO regops, public;

-- 1. Month-over-month intake and percentage change
WITH monthly AS (
    SELECT DATE_TRUNC('month', received_date)::date AS month,
           COUNT(*) AS submissions
    FROM submissions
    GROUP BY 1
), comparison AS (
    SELECT month, submissions,
           LAG(submissions) OVER (ORDER BY month) AS previous_month
    FROM monthly
)
SELECT month, submissions, previous_month,
       ROUND(100.0 * (submissions-previous_month) /
             NULLIF(previous_month,0), 2) AS mom_change_pct
FROM comparison
ORDER BY month;

-- 2. Publisher rank by completed task count within team
WITH publisher_counts AS (
    SELECT p.team, p.publisher_name,
           COUNT(*) FILTER (WHERE t.task_status='Completed') AS completed_tasks
    FROM publishers p
    LEFT JOIN publishing_tasks t ON t.assigned_to=p.publisher_id
    GROUP BY p.team, p.publisher_name
)
SELECT *, DENSE_RANK() OVER
       (PARTITION BY team ORDER BY completed_tasks DESC) AS team_rank
FROM publisher_counts
ORDER BY team, team_rank;

-- 3. Median task duration in days by task type
SELECT task_name,
       PERCENTILE_CONT(0.5) WITHIN GROUP
         (ORDER BY completion_date-start_date) AS median_duration_days
FROM publishing_tasks
WHERE completion_date IS NOT NULL AND start_date IS NOT NULL
GROUP BY task_name
ORDER BY task_name;

-- 4. Completed tasks after due date
SELECT task_id, task_name, due_date, completion_date,
       completion_date-due_date AS days_late
FROM publishing_tasks
WHERE completion_date > due_date
ORDER BY days_late DESC;

-- 5. Open overdue tasks
SELECT task_id, task_name, task_status, priority, due_date,
       as_of_date-due_date AS days_overdue
FROM publishing_tasks CROSS JOIN dataset_info
WHERE task_status IN ('Not Started','In Progress','Blocked')
  AND due_date < as_of_date
ORDER BY days_overdue DESC;

-- 6. Rolling three-month submission volume
WITH monthly AS (
    SELECT DATE_TRUNC('month', received_date)::date AS month,
           COUNT(*) AS intake
    FROM submissions
    GROUP BY 1
)
SELECT month, intake,
       SUM(intake) OVER (ORDER BY month
         ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS rolling_3_month_intake
FROM monthly
ORDER BY month;

-- 7. Publisher open-work share
WITH workload AS (
    SELECT p.publisher_id, p.publisher_name,
           COUNT(t.task_id) FILTER
             (WHERE t.task_status IN ('Not Started','In Progress','Blocked')) AS open_tasks
    FROM publishers p
    LEFT JOIN publishing_tasks t ON t.assigned_to=p.publisher_id
    GROUP BY p.publisher_id, p.publisher_name
)
SELECT publisher_name, open_tasks,
       ROUND(100.0*open_tasks/NULLIF(SUM(open_tasks) OVER (),0),2) AS workload_share_pct
FROM workload
ORDER BY open_tasks DESC;

-- Handover waiting time by priority (requires database/analytics_views.sql).
SELECT priority, COUNT(*) AS handovers,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY wait_hours)::numeric, 1) AS median_hours
FROM regops.v_handover
GROUP BY priority
ORDER BY median_hours, priority;
