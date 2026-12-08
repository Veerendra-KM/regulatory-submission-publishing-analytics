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
│   └── regulatory_analytics_project.sql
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

## Analytical questions

- Which authorities have the highest submission volumes?
- What is the monthly submission intake trend?
- What is the first-attempt validation pass rate?
- Which sequences required repeat validation?
- What is the average publishing task duration?
- Which tasks have overdue due dates?
- How is open work distributed across publishers?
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
2. Add SQL tests for sequence numbering and event chronology.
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

A GitHub Actions workflow in `.github/workflows/postgresql-validation.yml` provisions a temporary PostgreSQL 16 service, runs the database setup script and checks expected row counts and referential integrity on pushes and pull requests. This means the project can be tested in GitHub without installing PostgreSQL locally.

The workflow is an automated setup/data-integrity check. It does not certify the project as a validated regulatory system.
