-- Validation history and quality analytics
SET search_path TO regops, public;

-- 1. First validation attempt per sequence and first-pass rate by authority
WITH ranked AS (
    SELECT va.*,
           ROW_NUMBER() OVER
             (PARTITION BY sequence_id ORDER BY attempt_number, validation_date) AS rn
    FROM validation_attempts va
), first_attempt AS (
    SELECT * FROM ranked WHERE rn=1
)
SELECT a.authority_name,
       COUNT(*) AS sequences_with_validation,
       COUNT(*) FILTER
         (WHERE fa.validation_result IN ('Passed','Passed with Warnings')) AS first_attempt_passes,
       ROUND(100.0*COUNT(*) FILTER
         (WHERE fa.validation_result IN ('Passed','Passed with Warnings')) /
         NULLIF(COUNT(*),0),2) AS first_pass_rate_pct
FROM first_attempt fa
JOIN ectd_sequences es USING (sequence_id)
JOIN submissions s USING (submission_id)
JOIN authorities a USING (authority_id)
GROUP BY a.authority_name
ORDER BY first_pass_rate_pct DESC;

-- 2. Sequences failed initially but passed on a later attempt
WITH ranked AS (
    SELECT va.*,
           ROW_NUMBER() OVER
             (PARTITION BY sequence_id ORDER BY attempt_number) AS rn,
           FIRST_VALUE(validation_result) OVER
             (PARTITION BY sequence_id ORDER BY attempt_number) AS first_result
    FROM validation_attempts va
)
SELECT sequence_id,
       MAX(attempt_number) AS attempts_recorded,
       MAX(first_result) AS first_result,
       MAX(validation_result) FILTER
         (WHERE validation_result IN ('Passed','Passed with Warnings')) AS later_pass_result
FROM ranked
GROUP BY sequence_id
HAVING MAX(first_result)='Failed'
   AND BOOL_OR(validation_result IN ('Passed','Passed with Warnings'));

-- 3. Average validation attempts per sequence
SELECT ROUND(AVG(attempt_count),2) AS avg_attempts
FROM (
    SELECT sequence_id, COUNT(*) AS attempt_count
    FROM validation_attempts
    GROUP BY sequence_id
) x;

-- 4. Validation error and warning totals by tool
SELECT validation_tool,
       COUNT(*) AS attempts,
       SUM(error_count) AS total_errors,
       SUM(warning_count) AS total_warnings,
       ROUND(AVG(error_count),2) AS avg_errors_per_attempt
FROM validation_attempts
GROUP BY validation_tool
ORDER BY total_errors DESC;

-- 5. Sequences with no validation record
SELECT es.sequence_id, es.submission_id, es.sequence_number
FROM ectd_sequences es
LEFT JOIN validation_attempts va USING (sequence_id)
WHERE va.validation_id IS NULL
ORDER BY es.submission_id, es.sequence_number;
