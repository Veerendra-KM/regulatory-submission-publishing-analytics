# R Dashboard: Regulatory Submission & eCTD Publishing Analytics

This Shiny dashboard connects to the PostgreSQL `regops` schema created by the root repository's synthetic SQL generator.

![Executive overview of the Shiny app](../docs/images/shiny_overview.png)

![Handovers tab of the Shiny app](../docs/images/shiny_handovers.png)

## Contents

- Executive overview: submission volume, submitted count, on-time rate, first-pass validation and workload.
- eCTD lifecycle: sequence status, lifecycle operations, publishing duration, transmission and acknowledgement.
- Validation quality: first-attempt outcomes, validation attempts, errors and warnings by tool.
- Publishing productivity: task status, publisher workload, rework and overdue work.
- Handovers: wait between one task and the next, by step and by priority.
- Data exploration workbench: structure, skim profile, missingness, distinct counts, distributions, categorical frequencies, Pearson correlation, IQR outlier flags, grouped summaries and duplicate-row checks.

## 1. Create the database

From the repository root, create a PostgreSQL database and run the SQL generator:

```bash
createdb regulatory_analytics
psql -d regulatory_analytics -f database/regulatory_analytics_project.sql
```

The SQL script drops and recreates the `regops` schema. Use a disposable portfolio database.

## 2. Install R packages

Open R or RStudio in this folder:

```r
install.packages(c(
  "shiny", "bslib", "DBI", "RPostgres", "dplyr", "tidyr",
  "ggplot2", "plotly", "DT", "skimr", "scales",
  "lubridate", "bsicons"
))
```

## 3. Configure the PostgreSQL connection

Set these environment variables before launching the app. Do not hard-code credentials in app.R or commit passwords to GitHub.

Windows PowerShell example:

```powershell
$env:PGHOST="localhost"
$env:PGPORT="5432"
$env:PGDATABASE="regulatory_analytics"
$env:PGUSER="postgres"
$env:PGPASSWORD="YOUR_LOCAL_PASSWORD"
$env:PGSSLMODE="prefer"
```

macOS/Linux example:

```bash
export PGHOST="localhost"
export PGPORT="5432"
export PGDATABASE="regulatory_analytics"
export PGUSER="postgres"
export PGPASSWORD="YOUR_LOCAL_PASSWORD"
export PGSSLMODE="prefer"
```

For a managed database, use the host, port, database, username, password and SSL mode supplied by that provider. Follow your employer's security policy.

## 4. Run the dashboard

```r
shiny::runApp("app.R")
```

Or open `app.R` in RStudio and select **Run App**.

## Data exploration techniques covered

| Technique | Dashboard implementation | Why it matters |
|---|---|---|
| Structural profiling | dimensions, classes, `str()`, `skimr::skim()` | Understand the table before analysis |
| Data quality | missing counts, completeness, exact duplicate rows | Find gaps and repeated records |
| Cardinality | distinct count by field | Spot unexpected values and key candidates |
| Univariate numeric EDA | histograms and descriptive profile | Understand spread, skew and unusual values |
| Categorical EDA | frequency bars | Find dominant categories and rare levels |
| Bivariate analysis | grouped summaries | Compare numeric measures across categories |
| Correlation | Pearson correlation heatmap | Explore linear associations among numeric fields |
| Outlier screening | 1.5 × IQR fences | Flag unusual values for investigation |
| Time trends | monthly intake and milestone charts | Understand workload and operational timing |
| KPI analysis | on-time, first-pass, open and overdue metrics | Translate records into operational indicators |
| Drill-down | searchable and filterable tables | Trace a metric back to source records |

## Important interpretation notes

1. A correlation is not evidence of causation.
2. IQR flags are review candidates, not automatic errors. Do not delete outliers without domain investigation.
3. Missing values are not automatically zero. Determine whether they mean not applicable, not yet completed, or unknown.
4. Exact duplicate rows are different from duplicate business keys. For example, validate uniqueness of `submission_ref`, `(submission_id, sequence_number)`, and `(sequence_id, attempt_number)`.
5. First-pass validation is calculated from the earliest attempt per sequence. The denominator is sequences with at least one validation attempt.
6. Submission-level, sequence-level, attempt-level and task-level tables have different grains. Aggregate child tables before joining to prevent inflated counts.
7. Synthetic records and generated milestones are for learning only. This dashboard is not a validated system and must not be used for regulatory decisions.

## Suggested next analyses

- Median and 90th percentile publishing turnaround by authority and submission type.
- First-pass validation trend by month and profile.
- Failed-first-pass recovery rate.
- Rework rate by task type and publisher.
- Work-in-progress ageing buckets (0–3, 4–7, 8–14, 15+ days).
- Control charts for monthly task duration after confirming enough observations and stable process definitions.
- Pareto analysis of validation error categories once detailed error codes are added to the data model.

## Troubleshooting

- **Connection refused:** confirm PostgreSQL is running and PGHOST/PGPORT are correct.
- **Password authentication failed:** check PGUSER and PGPASSWORD.
- **Schema not found:** run the root SQL setup script against the same PGDATABASE.
- **Package missing:** install the packages listed above.
- **SSL error:** set PGSSLMODE to the mode required by your database provider; do not disable SSL for a remote production database.
