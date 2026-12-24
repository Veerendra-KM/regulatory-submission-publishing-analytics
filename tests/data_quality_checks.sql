-- Fails (non-zero psql exit with ON_ERROR_STOP=1) if any 'rule' check has violations.
SET search_path TO regops, public;

SELECT check_id, kind, violations, description FROM v_data_quality ORDER BY check_id;

DO $$
DECLARE
    failed text;
BEGIN
    SELECT string_agg(check_id || ' (' || violations || ')', ', ' ORDER BY check_id)
      INTO failed
      FROM regops.v_data_quality
     WHERE kind = 'rule' AND violations > 0;
    IF failed IS NOT NULL THEN
        RAISE EXCEPTION 'Data-quality rules failed: %', failed;
    END IF;
    RAISE NOTICE 'All data-quality rules passed.';
END $$;
