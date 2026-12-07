-- Basic regulatory operations analysis
SET search_path TO regops, public;

-- 1. Total submissions by authority
SELECT a.authority_name, COUNT(*) AS submission_count
FROM submissions s
JOIN authorities a USING (authority_id)
GROUP BY a.authority_name
ORDER BY submission_count DESC;

-- 2. Monthly intake
SELECT DATE_TRUNC('month', received_date)::date AS intake_month,
       COUNT(*) AS submissions_received
FROM submissions
GROUP BY 1
ORDER BY 1;

-- 3. Submission status distribution
SELECT current_status, COUNT(*) AS submission_count
FROM submissions
GROUP BY current_status
ORDER BY submission_count DESC;

-- 4. Product submission volume
SELECT p.product_name, COUNT(*) AS submission_count
FROM submissions s
JOIN products p USING (product_id)
GROUP BY p.product_name
ORDER BY submission_count DESC;

-- 5. Open tasks by task type and status
SELECT task_name, task_status, COUNT(*) AS task_count
FROM publishing_tasks
GROUP BY task_name, task_status
ORDER BY task_name, task_status;
