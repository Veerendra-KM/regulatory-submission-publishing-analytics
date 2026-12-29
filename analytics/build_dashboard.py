"""Build docs/dashboard.html, a self-contained interactive dashboard.

Needs psql and the PG* environment variables, with the database and
database/analytics_views.sql loaded. No Python packages are required.

    python analytics/build_dashboard.py
"""

import json
from pathlib import Path

from build_report import query

ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = ROOT / "analytics" / "dashboard_template.html"
OUTPUT = ROOT / "docs" / "dashboard.html"

# One record per submission, so every filter applies to every chart.
SQL = """
WITH first_val AS (
    SELECT es.submission_id,
           COUNT(*) AS n,
           COUNT(*) FILTER (WHERE va.validation_result <> 'Failed') AS passed
    FROM validation_attempts va
    JOIN ectd_sequences es USING (sequence_id)
    WHERE va.attempt_number = 1
    GROUP BY es.submission_id
), turnaround AS (
    SELECT submission_id,
           STRING_AGG((published_date - planned_date)::text, ' ' ORDER BY sequence_id) AS days
    FROM ectd_sequences
    WHERE published_date IS NOT NULL AND planned_date IS NOT NULL
    GROUP BY submission_id
), errors AS (
    SELECT es.submission_id, STRING_AGG(e.error_code, ' ' ORDER BY e.error_id) AS codes
    FROM validation_errors e
    JOIN validation_attempts va USING (validation_id)
    JOIN ectd_sequences es USING (sequence_id)
    GROUP BY es.submission_id
), waits AS (
    SELECT submission_id, STRING_AGG(step_order || ':' || hours || ':' || n, ' ' ORDER BY step_order) AS waits
    FROM (
        SELECT es.submission_id, h.step_order,
               ROUND(SUM(h.wait_hours)::numeric, 1) AS hours, COUNT(*) AS n
        FROM v_handover h
        JOIN ectd_sequences es USING (sequence_id)
        GROUP BY es.submission_id, h.step_order
    ) w
    GROUP BY submission_id
), open_by_publisher AS (
    SELECT submission_id, STRING_AGG(assigned_to || ':' || n, ' ' ORDER BY assigned_to) AS tasks
    FROM (
        SELECT es.submission_id, t.assigned_to, COUNT(*) AS n
        FROM publishing_tasks t
        JOIN ectd_sequences es USING (sequence_id)
        WHERE t.task_status IN ('Not Started', 'In Progress', 'Blocked')
        GROUP BY es.submission_id, t.assigned_to
    ) x
    GROUP BY submission_id
)
SELECT a.authority_code AS authority,
       s.submission_type AS type,
       TO_CHAR(s.received_date, 'YYYY-MM') AS month,
       s.current_status AS status,
       CASE WHEN s.current_status IN ('Submitted', 'Acknowledged')
            THEN (s.submitted_date <= s.target_date)::int END AS on_time,
       COALESCE(f.n, 0) AS first_attempts,
       COALESCE(f.passed, 0) AS first_passes,
       COALESCE(t.days, '') AS turnaround,
       COALESCE(o.tasks, '') AS open_tasks,
       COALESCE(x.codes, '') AS errors,
       COALESCE(w.waits, '') AS waits
FROM submissions s
JOIN authorities a USING (authority_id)
LEFT JOIN first_val f USING (submission_id)
LEFT JOIN turnaround t USING (submission_id)
LEFT JOIN open_by_publisher o USING (submission_id)
LEFT JOIN errors x USING (submission_id)
LEFT JOIN waits w USING (submission_id)
ORDER BY s.submission_id
"""


def main():
    rows = []
    for r in query(SQL):
        rows.append([
            r["authority"], r["type"], r["month"], r["status"],
            None if r["on_time"] == "" else int(r["on_time"]),
            int(r["first_attempts"]), int(r["first_passes"]),
            [int(d) for d in r["turnaround"].split()],
            [[int(v) for v in pair.split(":")] for pair in r["open_tasks"].split()],
            r["errors"].split(),
            [[float(v) for v in w.split(":")] for w in r["waits"].split()],
        ])
    data = {
        "asOf": query("SELECT as_of_date FROM v_as_of")[0]["as_of_date"],
        "publishers": {
            r["publisher_id"]: r["publisher_name"]
            for r in query("SELECT publisher_id, publisher_name FROM publishers ORDER BY 1")
        },
        "errorNames": {
            r["error_code"]: r["description"]
            for r in query("SELECT error_code, description FROM validation_error_codes ORDER BY 1")
        },
        "steps": {
            r["step_order"]: f"{r['from_task']} to {r['to_task']}"
            for r in query("SELECT step_order, from_task, to_task FROM v_handover_by_step ORDER BY 1")
        },
        "rows": rows,
    }
    payload = json.dumps(data, separators=(",", ":")).replace("<", "\\u003c")
    OUTPUT.write_text(
        TEMPLATE.read_text(encoding="utf-8").replace("/*DATA*/null", payload),
        encoding="utf-8",
    )
    print(f"Wrote {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
