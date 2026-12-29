"""Rebuild the charts and the KPI report from the database.

Needs: psql on PATH, matplotlib, and the standard PG* environment variables.
Load database/regulatory_analytics_project.sql and database/analytics_views.sql first.

    python analytics/build_report.py
"""

import csv
import datetime as dt
import io
import subprocess
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
IMAGES = ROOT / "docs" / "images"
REPORT = ROOT / "docs" / "analytics_report.md"

BLUE, ORANGE = "#257de0", "#f47230"
SURFACE, INK, MUTED, GRID = "#ffffff", "#191919", "#666666", "#e6e6e6"
NOTE = "Synthetic training data"


def query(sql):
    out = subprocess.run(
        ["psql", "-X", "-q", "--csv", "-v", "ON_ERROR_STOP=1",
         "-c", "SET search_path TO regops, public", "-c", sql],
        check=True, capture_output=True, text=True,
    ).stdout
    return list(csv.DictReader(io.StringIO(out)))


def figure(title, height=4.0):
    fig, ax = plt.subplots(figsize=(8.5, height), layout="constrained")
    fig.patch.set_facecolor(SURFACE)
    ax.set_facecolor(SURFACE)
    ax.set_title(title, loc="left", color=INK, fontsize=13, fontweight="bold")
    ax.tick_params(colors=MUTED, length=0)
    for side in ax.spines.values():
        side.set_visible(False)
    return fig, ax


def save(fig, name):
    fig.supxlabel(NOTE, x=0.99, ha="right", color=MUTED, fontsize=8)
    fig.savefig(IMAGES / name, dpi=160, facecolor=SURFACE)
    plt.close(fig)


def hbar(name, title, labels, values, height=4.0):
    fig, ax = figure(title, height)
    bars = ax.barh(labels, values, color=BLUE, height=0.65)
    ax.invert_yaxis()
    ax.bar_label(bars, padding=4, color=INK, fontsize=9)
    ax.set_xticks([])
    ax.margins(x=0.1)
    save(fig, name)


def month(text):
    return dt.date.fromisoformat(text)


def table(rows, columns):
    head = "| " + " | ".join(columns.values()) + " |\n"
    head += "|" + "---|" * len(columns) + "\n"
    return head + "".join(
        "| " + " | ".join(row[c] or "n/a" for c in columns) + " |\n" for row in rows
    )


def main():
    IMAGES.mkdir(parents=True, exist_ok=True)
    as_of = query("SELECT as_of_date FROM v_as_of")[0]["as_of_date"]

    intake = query("SELECT * FROM v_monthly_intake ORDER BY month")
    x = [month(r["month"]) for r in intake]
    fig, ax = figure("Monthly submission intake")
    ax.plot(x, [int(r["intake"]) for r in intake], color=BLUE, lw=2, label="Submissions received")
    ax.plot(x, [float(r["rolling_3_month_avg"]) for r in intake], color=ORANGE, lw=2,
            label="3-month average")
    ax.set_ylim(0)
    ax.grid(axis="y", color=GRID)
    ax.legend(frameon=False, labelcolor=INK, loc="lower left")
    save(fig, "monthly_intake.png")

    status = query("SELECT * FROM v_submission_status ORDER BY submissions DESC, current_status")
    hbar("submission_status.png", "Submissions by current status",
         [r["current_status"] for r in status], [int(r["submissions"]) for r in status])

    first = query("SELECT * FROM v_first_pass_by_month ORDER BY month")
    fig, ax = figure("First-pass validation rate by month of first attempt (%)")
    ax.plot([month(r["month"]) for r in first], [float(r["first_pass_pct"]) for r in first],
            color=BLUE, lw=2)
    ax.set_ylim(0, 100)
    ax.grid(axis="y", color=GRID)
    save(fig, "first_pass_trend.png")

    turn = query("SELECT * FROM v_turnaround_by_authority ORDER BY authority_code")
    codes = [r["authority_code"] for r in turn]
    fig, ax = figure("Planned-to-published days by authority")
    median = [float(r["median_days"]) for r in turn]
    p90 = [float(r["p90_days"]) for r in turn]
    ax.hlines(codes, median, p90, color=GRID, lw=2, zorder=1)
    ax.scatter(median, codes, s=70, color=BLUE, label="Median", zorder=2)
    ax.scatter(p90, codes, s=70, color=ORANGE, marker="D", label="90th percentile", zorder=2)
    ax.set_xlim(0, max(p90) + 2)
    ax.invert_yaxis()
    ax.grid(axis="x", color=GRID)
    ax.legend(frameon=False, labelcolor=INK, loc="lower left")
    save(fig, "turnaround_by_authority.png")

    ageing = query("SELECT * FROM v_open_task_ageing ORDER BY bucket_order")
    hbar("open_task_ageing.png", f"Open publishing tasks by days overdue at {as_of}",
         [r["age_bucket"] for r in ageing], [int(r["open_tasks"]) for r in ageing], 3.2)

    rework = query("SELECT * FROM v_rework_by_task ORDER BY rework_pct DESC, task_name")
    hbar("rework_by_task.png", "Started tasks with rework, by task type (%)",
         [r["task_name"] for r in rework], [float(r["rework_pct"]) for r in rework], 3.6)

    errors = query("SELECT * FROM v_error_pareto ORDER BY errors DESC, error_code")
    hbar("error_pareto.png", "Validation errors by type",
         [r["description"] for r in errors], [int(r["errors"]) for r in errors], 3.6)

    handover = query("SELECT * FROM v_handover_by_step ORDER BY step_order")
    for row in handover:
        row["step"] = f"{row['from_task']} to {row['to_task']}"
    hbar("handover_wait.png", "Median wait before the next task starts (working hours)",
         [r["step"] for r in handover], [float(r["median_hours"]) for r in handover], 3.6)

    quality = query("SELECT * FROM v_data_quality ORDER BY check_id")

    scorecard = query("SELECT * FROM v_authority_scorecard ORDER BY authority_code")
    tools = query(
        "SELECT validation_tool, COUNT(*) AS attempts, "
        "COUNT(*) FILTER (WHERE validation_result = 'Failed') AS failed "
        "FROM validation_attempts GROUP BY 1 ORDER BY 1")

    REPORT.write_text(
        "# Analytics report\n\n"
        "Generated by `analytics/build_report.py` from the synthetic dataset. "
        f"Do not edit by hand. Reporting date: {as_of}.\n\n"
        "## Authority scorecard\n\n"
        + table(scorecard, {"authority_code": "Authority", "submissions": "Submissions",
                            "on_time_pct": "On time %", "first_pass_pct": "First pass %"})
        + "\nOn time % counts Submitted and Acknowledged submissions only.\n\n"
        "## Open task ageing\n\n"
        + table(ageing, {"age_bucket": "Days overdue", "open_tasks": "Open tasks"})
        + "\n## Handover waiting time\n\n"
        + table(handover, {"step": "Handover", "handovers": "Count",
                           "median_hours": "Median working hours",
                           "p90_hours": "90th percentile working hours",
                           "median_calendar_hours": "Median calendar hours"})
        + "\nTime from one task's completion to the next task's start. Working hours are "
        "Monday to Friday, 09:00 to 17:00, without public holidays.\n\n"
        "## Validation outcomes by tool\n\n"
        + table(tools, {"validation_tool": "Tool", "attempts": "Attempts", "failed": "Failed"})
        + "\n"
        "## Validation errors by type\n\n"
        + table(errors, {"error_code": "Code", "description": "Error", "errors": "Errors",
                         "share_pct": "Share %", "cumulative_pct": "Cumulative %"})
        + "\n"
        "## Data-quality checks\n\n"
        + table(quality, {"check_id": "Check", "description": "Description",
                          "violations": "Violations"}),
        encoding="utf-8",
    )
    print(f"Wrote {REPORT.relative_to(ROOT)} and {len(list(IMAGES.glob('*.png')))} charts")


if __name__ == "__main__":
    main()
