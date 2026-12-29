# Regulatory Submission Tracking & Publishing Analytics

A PostgreSQL portfolio project that models pharmaceutical regulatory submission operations and analyses eCTD publishing performance using synthetic training data.

> **Data notice:** All companies, products, people, submission identifiers, dates and operational records in this project are fictional and generated for learning. They are not real regulatory records and must not be used for regulatory decisions.

## Project goals

- Model products, health authorities, submissions, eCTD sequences, validation attempts, publishing tasks and workflow events.
- Analyse submission volume, publishing workload, validation quality, rework and timeliness.
- Practise PostgreSQL joins, CTEs, window functions, date arithmetic, aggregate filters and analytical views.
- Prepare a foundation for a Power BI regulatory operations dashboard.

## Technology

- PostgreSQL 14+
- SQL
- R, RStudio and Shiny
- dplyr, tidyr, ggplot2, Plotly and DT
- tidymodels ecosystem, ranger and forecast for advanced analytics
- Optional: pgAdmin 4, Power BI

## Repository structure

```text
.
├── README.md
├── database/
│   ├── regulatory_analytics_project.sql
│   └── analytics_views.sql
├── analytics/
│   ├── build_report.py
│   ├── build_dashboard.py
│   ├── dashboard_template.html
│   └── requirements.txt
├── tests/
│   └── data_quality_checks.sql
├── docs/
│   ├── analytics_report.md
│   ├── dashboard.html
│   ├── portfolio_case_study.md
│   └── images/
├── power_bi/
├── documentation/
│   ├── database_schema.md
│   └── data_dictionary.md
├── sql_queries/
│   ├── basic_analysis.sql
│   ├── advanced_analytics.sql
│   └── validation_analytics.sql
├── interview_questions/
│   └── 25_advanced_sql_questions.md
├── r_dashboard/
│   ├── app.R
│   ├── eda_techniques.R
│   ├── advanced_analytics.R
│   ├── README.md
│   ├── ADVANCED_ANALYTICS.md
│   └── MODEL_CARD.md
└── .gitignore
```

## Quick start

1. Install PostgreSQL 14 or later.
2. Create a database:

   ```sql
   CREATE DATABASE regulatory_analytics;
   ```

3. Run `database/regulatory_analytics_project.sql` against that database using pgAdmin Query Tool or `psql`.
4. The script creates a `regops` schema and populates synthetic data.
5. Start with the queries in `sql_queries/`.
6. For the R dashboard, follow [R dashboard setup](r_dashboard/README.md).
7. For predictive modelling, process control and root-cause exploration, follow [Advanced analytics](r_dashboard/ADVANCED_ANALYTICS.md).

Example using psql:

```bash
psql -d regulatory_analytics -f database/regulatory_analytics_project.sql
```

The script drops and recreates the `regops` schema. **Do not run it in a database containing data you need to preserve.**

## Main entities

| Table | Purpose |
|---|---|
| `products` | Fictional product master data |
| `authorities` | Health authority reference data |
| `publishers` | Fictional publishing team members |
| `submissions` | Submission-level project/request record |
| `ectd_sequences` | Sequence and lifecycle-operation history |
| `validation_attempts` | Validation attempts, outcomes, errors and warnings |
| `publishing_tasks` | Publishing work queue, assignments and rework |
| `workflow_events` | Submission and sequence milestone history |

## Workflow diagrams

### Data pipeline

```mermaid
flowchart LR
    G["SQL generator<br/>synthetic data"] --> DB[("PostgreSQL<br/>regops schema")]
    DB --> V["Analytics views<br/>analytics_views.sql"]
    V --> Q["Data-quality rules<br/>data_quality_checks.sql"]
    V --> C["build_report.py<br/>charts and KPI report"]
    DB --> S["R Shiny dashboard"]
    DB --> A["R advanced analytics"]
    DB --> P["Power BI (build guide)"]
```

### Submission publishing lifecycle

The operational flow that the synthetic timelines follow.

```mermaid
flowchart TD
    R([Request received]) --> I[In progress] --> QC[Document and hyperlink QC]
    QC --> PUB[Publish eCTD sequence] --> VAL{Validation passed?}
    VAL -- No --> FIX[Rework] --> PUB
    VAL -- "Yes, or with warnings" --> READY[Ready to submit] --> TX[Transmitted]
    TX --> ACK([Acknowledged by authority])
    I -.-> HOLD[On hold or cancelled]
```

### Data model

```mermaid
erDiagram
    PRODUCTS ||--o{ SUBMISSIONS : has
    AUTHORITIES ||--o{ SUBMISSIONS : receives
    PUBLISHERS ||--o{ SUBMISSIONS : leads
    SUBMISSIONS ||--o{ ECTD_SEQUENCES : contains
    ECTD_SEQUENCES ||--o{ VALIDATION_ATTEMPTS : "validated by"
    VALIDATION_ATTEMPTS ||--o{ VALIDATION_ERRORS : records
    VALIDATION_ERROR_CODES ||--o{ VALIDATION_ERRORS : classifies
    ECTD_SEQUENCES ||--o{ PUBLISHING_TASKS : "worked through"
    PUBLISHERS ||--o{ PUBLISHING_TASKS : assigned
    SUBMISSIONS ||--o{ WORKFLOW_EVENTS : logs
    ECTD_SEQUENCES ||--o{ WORKFLOW_EVENTS : logs
```

### Analytics map

```mermaid
mindmap
  root((Publishing analytics))
    Demand
      Monthly intake
      Status mix
      Intake forecast
    Quality
      First-pass rate
      Repeat validation
      Data-quality rules
    Timeliness
      On-time submissions
      Turnaround percentiles
      I-MR control charts
    Workload
      Open task ageing
      Publisher share
      Rework
```

## Interactive dashboard

[`docs/dashboard.html`](docs/dashboard.html) is a single file with no server or internet connection needed. Download it and open it in a browser. GitHub shows the source rather than running it.

It filters by authority, year received and submission type, and every chart has a table view.

![Interactive dashboard](docs/images/dashboard_preview.png)

## Visual analytics

All figures come from the synthetic dataset, so they show how the analysis works and say nothing about real authorities or teams. The full tables, including an authority scorecard, are in the [analytics report](docs/analytics_report.md).

| | |
|---|---|
| ![Monthly submission intake](docs/images/monthly_intake.png) | ![Submissions by status](docs/images/submission_status.png) |
| ![First-pass validation trend](docs/images/first_pass_trend.png) | ![Turnaround by authority](docs/images/turnaround_by_authority.png) |
| ![Open task ageing](docs/images/open_task_ageing.png) | ![Rework by task type](docs/images/rework_by_task.png) |
| ![Validation errors by type](docs/images/error_pareto.png) | ![Median wait between tasks](docs/images/handover_wait.png) |

### Data quality

`tests/data_quality_checks.sql` runs 18 checks on sequence numbering, event and task chronology, agreement between statuses and dates, and future-dated records. All must have zero violations, or CI fails.

### How the synthetic data behaves

The generator builds each sequence as one timeline up to a fixed reporting date of 30 September 2026. Its values are pseudo-random but repeatable, so every load is identical. These patterns are **designed in**, so finding them demonstrates the method and is not evidence about real regulators or teams:

- IND, NDA, BLA and Supplement are used only for FDA; other authorities use MAA, Variation, Renewal and Response.
- FDA and EMA work takes longer and fails first-pass validation more often.
- First-pass failure is likelier for initial sequences and less experienced lead publishers.
- Rework is likelier for XML backbone and hyperlink tasks and less experienced assignees.
- A sequence's seven tasks run one after another. Waits are longer before Publishing and Technical QC, and shorter for Critical work. Tasks start and finish only in working time, Monday to Friday, 09:00 to 17:00, and waits are counted in working hours. Sequence dates such as publication can still fall on a weekend, and public holidays are not modelled.
- The validation tool is assigned independently of the outcome.
- Error codes (`SYN-001` to `SYN-007`) are invented, with broken links and PDF problems made the most common. They are not any authority's criteria.

The rework classifier picks up only part of the designed signal. In the CI run of 25 December 2026 on 3,000 submissions it scored ROC AUC 0.64 and accuracy 0.80, but sensitivity was below 0.01: at the default threshold it almost never predicts rework. About 80% of started tasks have none, so the accuracy is no better than always answering "no".

Most submissions are already acknowledged, because the data covers almost five years and a sequence takes weeks.

### Rebuild the charts

```bash
psql -d regulatory_analytics -v ON_ERROR_STOP=1 -f database/regulatory_analytics_project.sql
psql -d regulatory_analytics -v ON_ERROR_STOP=1 -f database/analytics_views.sql
psql -d regulatory_analytics -v ON_ERROR_STOP=1 -f tests/data_quality_checks.sql
pip install -r analytics/requirements.txt
PGDATABASE=regulatory_analytics python analytics/build_report.py
PGDATABASE=regulatory_analytics python analytics/build_dashboard.py
```

## First-pass failure model

`r_dashboard/first_pass_model.R` fits a logistic regression to predict which sequences fail their first validation, and tests it on a later time period. On the current data it scores only slightly above a simple rule, so treat it as a worked example of evaluating a model. See the [results and charts](docs/first_pass_model.md).

```bash
PGDATABASE=regulatory_analytics Rscript r_dashboard/first_pass_model.R
```

Presenting this project? See the [walkthrough and likely questions](docs/project_walkthrough.md).

## Analytical questions

- Which authorities have the highest submission volumes?
- What is the monthly submission intake trend?
- What is the first-attempt validation pass rate?
- Which sequences required repeat validation?
- What is the average publishing task duration?
- Which tasks have overdue due dates?
- How is open work distributed across publishers?
- Where does work wait longest between tasks?
- Which products have the most overdue submissions?

## Important modelling notes

- A submission and an eCTD sequence are different grains. One submission can have multiple sequences.
- Validation history is stored as multiple attempts per sequence.
- Publishing tasks are tracked separately from sequence status.
- Transmission, acknowledgement and approval are distinct regulatory milestones. This training model tracks transmission and acknowledgement; it does not model authority approval decisions in detail.
- The sample generator is designed for SQL practice, not as a validated regulatory system. Some generated combinations are intentionally simplified.

## Analytics capabilities

### Interactive R dashboard
The `r_dashboard/app.R` Shiny application includes:
- Executive submission overview and filters.
- eCTD sequence lifecycle and milestone analysis.
- Validation quality and first-pass outcome analysis.
- Publishing workload, rework and overdue task analysis.
- Handover waiting time between tasks, by step and priority.
- Interactive EDA workbench for structure, missingness, distributions, correlations, outlier flags and grouped summaries.

### Complete exploratory data analysis
Run `source("eda_techniques.R")` from `r_dashboard/` to create table-level profiles, missingness and duplicate checks, descriptive statistics, histograms, density plots, boxplots, categorical frequencies, correlation analysis, cross-tabs, grouped summaries and an HTML EDA report.

### Advanced analytics
Run `source("advanced_analytics.R")` from `r_dashboard/` to demonstrate:
- A random forest model for synthetic publishing-task rework classification, with stratified train/test split, cross-validation and held-out evaluation.
- Individuals and Moving Range process-control charts for planned-to-published turnaround.
- Pareto-style validation error and rework breakdowns for root-cause exploration.
- An exploratory six-month ARIMA forecast of monthly submission intake.

Read [Advanced analytics documentation](r_dashboard/ADVANCED_ANALYTICS.md) and the [model card](r_dashboard/MODEL_CARD.md) for methods, assumptions and limitations.

## Suggested next steps

1. Validate row counts and referential integrity after loading.
2. Add public holidays by region, and keep publication and transmission dates to working days.
3. Compare predictive models against simple baselines and validate on a later time period.
4. Obtain approved representative data before interpreting any operational prediction.
5. Extend the model with application numbers, markets, submission units, content plans and authority-specific metadata where appropriate.

## Authoring / portfolio note

Describe this project as a **synthetic regulatory operations analytics prototype**. Do not imply that it is an actual production publishing system or that the generated records represent FDA, EMA or other authority submissions.

## Portfolio documentation

- [R Shiny dashboard](r_dashboard/app.R)
- [R dashboard setup guide](r_dashboard/README.md)
- [Complete EDA techniques](r_dashboard/eda_techniques.R)
- [Advanced analytics guide](r_dashboard/ADVANCED_ANALYTICS.md)
- [Synthetic rework model card](r_dashboard/MODEL_CARD.md)
- [Portfolio case study and KPI definitions](docs/portfolio_case_study.md)
- [Power BI dashboard build guide](power_bi/dashboard_build_guide.md)
- [DAX measures](power_bi/dax_measures.dax)
- [Database schema](documentation/database_schema.md)
- [Data dictionary](documentation/data_dictionary.md)
- [25 advanced SQL interview questions](interview_questions/25_advanced_sql_questions.md)

## Automated database validation

A GitHub Actions workflow in `.github/workflows/postgresql-validation.yml` provisions a temporary PostgreSQL 16 service, runs the database setup script, checks expected row counts, referential integrity and data-quality rules, and confirms the committed analytics report and dashboard match the data. A second job runs the R advanced analytics and keeps its outputs as a downloadable artifact. This means the project can be tested in GitHub without installing PostgreSQL locally.

The workflow is an automated setup/data-integrity check. It does not certify the project as a validated regulatory system.
