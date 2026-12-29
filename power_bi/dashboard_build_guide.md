# Power BI Dashboard Build Guide

## Dashboard title
**Regulatory Submission Tracking & Publishing Analytics**

This dashboard uses the synthetic PostgreSQL dataset in the `regops` schema. It is a portfolio prototype, not a validated regulatory system.

## 1. Connect Power BI to PostgreSQL

1. Open Power BI Desktop.
2. Select **Get Data → PostgreSQL database**.
3. Enter your PostgreSQL server and database names.
4. Select **Import** mode for this portfolio prototype.
5. Expand the `regops` schema and load:
   - `submissions`
   - `products`
   - `authorities`
   - `publishers`
   - `ectd_sequences`
   - `validation_attempts`
   - `publishing_tasks`
   - `workflow_events`
   - `validation_errors` and `validation_error_codes` (relate errors to `validation_attempts` on validation_id, codes to errors on error_code)
   - `dataset_info` (the fixed reporting date; leave it unrelated to other tables)
   - `v_submission_overview`
   - `v_first_pass_validation`
   - `v_publishing_task_performance`
   - `v_handover` (created by `database/analytics_views.sql`)
6. Select **Transform Data** and check date and timestamp columns have the correct data types.
7. Apply changes.

If the PostgreSQL connector requests a provider, install the Npgsql provider version supported by your Power BI Desktop installation. Follow your organization's IT policy before installing drivers.

## 2. Model relationships

Use a star-schema-inspired model. Keep dimension tables on the one side and fact tables on the many side.

| One side | Many side | Key |
|---|---|---|
| products | submissions | product_id |
| authorities | submissions | authority_id |
| publishers | submissions | lead_publisher_id to publisher_id |
| submissions | ectd_sequences | submission_id |
| ectd_sequences | validation_attempts | sequence_id |
| ectd_sequences | publishing_tasks | sequence_id |
| submissions | workflow_events | submission_id |
| ectd_sequences | workflow_events | sequence_id |

Recommended settings:
- Cardinality: One-to-many.
- Cross-filter direction: Single, from dimension/parent to fact/child.
- Keep the two workflow-event relationships inactive or use only the submission relationship for the main overview to avoid ambiguous filter paths.
- Do not create a direct relationship between validation_attempts and publishing_tasks.
- Use `v_first_pass_validation` as a one-row-per-sequence validation summary related to `ectd_sequences` by sequence_id.
- Avoid loading both `v_submission_overview` and all of its source dimensions if you do not need the denormalized view. If you load the view, use it for visuals only or carefully avoid duplicate/ambiguous filter paths.

## 3. Create a date table

Create a calculated table using the DAX in `dax_measures.dax`. Mark it as the date table using its Date column. Create an active relationship from Date[Date] to submissions[received_date]. For charts based on submitted_date, use a role-playing date table or USERELATIONSHIP in measures.

## 4. Dashboard pages

### Page 1: Executive Overview
Top KPI cards:
- Total Submissions
- Submitted / Acknowledged
- On-time Submission Rate
- First-pass Validation Rate
- Open Publishing Tasks
- Overdue Publishing Tasks

Visuals:
- Monthly submission intake (line chart)
- Submission status distribution (donut)
- Submission volume by authority (bar)
- Submission volume by product (bar)
- Submission timeliness (stacked bar)

Slicers:
- Received date
- Authority
- Product
- Submission type
- Current status

### Page 2: eCTD Lifecycle
Visuals:
- Sequence count by lifecycle operation
- Sequence count by status
- Sequence volume by authority
- Average time from planned to published
- Transmission and acknowledgement trend
- Submission-to-sequence drill-through table

Useful fields:
- ectd_sequences[sequence_number]
- ectd_sequences[lifecycle_operation]
- ectd_sequences[sequence_status]
- ectd_sequences[planned_date]
- ectd_sequences[published_date]
- ectd_sequences[transmitted_date]
- ectd_sequences[acknowledgement_date]

### Page 3: Validation Quality
Visuals:
- First-pass validation rate by authority
- Validation outcome distribution
- Average attempts per sequence
- Total errors and warnings by validation tool
- Failed sequences that passed on a later attempt

Use `v_first_pass_validation` for first-attempt outcome analysis. Use `validation_attempts` for attempt-level trends and error analysis.

### Page 4: Publishing Productivity
Visuals:
- Open tasks by publisher
- Overdue tasks by priority
- Average task duration by task type
- Completed tasks by publisher
- Rework count by task type
- Task status distribution
- Median handover wait by next task (`v_handover[to_task]`, sorted by `step_order`)

Use `publishing_tasks` and `publishers`.

## 5. Formatting recommendations

- Page size: 16:9 widescreen.
- Use a restrained navy, teal and neutral palette.
- Use consistent date formats (e.g. 07-Dec-2026).
- Use whole numbers for counts and one decimal place for percentages or durations.
- Add descriptive titles and tooltips explaining KPI definitions.
- Add a footer: "Synthetic training data | Portfolio prototype | Not for regulatory decision-making".
- Add drill-through from authority and product charts to a submission detail page.

## 6. Data quality checks before publishing

1. Confirm total submission count is 3,000.
2. Confirm every submission has a valid product and authority.
3. Confirm sequence numbers are unique within each submission.
4. Confirm validation attempt numbers are unique within each sequence.
5. Check whether completed tasks have completion dates.
6. Check whether transmitted sequences have transmission dates.
7. Check whether acknowledged sequences have acknowledgement dates.
8. Explain that generated event dates and statuses are simplified training data.

## 7. Suggested portfolio screenshots

Capture these views after building:
1. Executive Overview with all KPI cards.
2. Monthly submission trend and authority breakdown.
3. Validation quality page.
4. Publishing productivity page.
5. Model view showing the table relationships.

Save the PBIX file as `Regulatory_Submission_Publishing_Analytics.pbix` and add screenshots to a `power_bi/screenshots/` folder before sharing the portfolio.
