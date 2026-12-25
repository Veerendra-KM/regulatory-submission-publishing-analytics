# Advanced Analytics: Predictive, Process Control and Root-Cause Exploration

This extension adds reproducible advanced analytics to the Regulatory Submission & eCTD Publishing Analytics portfolio.

## Run

From the repository's `r_dashboard` directory, configure the same PostgreSQL environment variables documented in `README.md`, then install:

```r
install.packages(c(
  "DBI", "RPostgres", "dplyr", "tidyr", "ggplot2", "readr",
  "lubridate", "rsample", "recipes", "parsnip", "workflows",
  "yardstick", "tune", "ranger", "forecast"
))
```

Run:

```r
source("advanced_analytics.R")
```

Outputs are written to `advanced_analytics_output/`.

## Included analytical work

### 1. Predictive modelling: task rework risk

- Binary target: `rework_count > 0`.
- Predictors: task type, priority, publisher team and experience, sequence type, lifecycle operation, publishing tool, authority region and submission type.
- Excludes row identifiers and post-outcome variables.
- Stratified 80/20 train/test split.
- Five-fold cross-validation on training data.
- Random forest classifier.
- ROC AUC, accuracy, sensitivity and specificity.
- Held-out predictions, confusion matrix and permutation-based variable importance.

The model is a learning exercise on repeatable synthetic data with designed-in patterns. It is not a validated predictor of real publishing rework. A useful next iteration would use real, approved historical observations with timestamps and process context, define the prediction point, and validate on a later time period.

### 2. Statistical process control

- Individuals (I) chart for planned-to-published calendar days.
- Moving Range (MR) chart.
- Three-sigma exploratory limits.
- Observation-level data with outside-limit flags.

The synthetic generator makes turnaround values formula-driven. Consequently, this chart is a coding demonstration, not evidence that a real process is stable or capable. For operational use, establish a rational subgroup, stable measurement definition and baseline period.

### 3. Root-cause exploration

- Validation error and warning counts by tool, profile and authority.
- Rework volume and rate by task, priority, authority and submission type.
- Pareto-style ranking of high-volume categories.

These are diagnostic leads, not causal findings. Confirm with process owners, error-code taxonomies, document-level details and a structured investigation before claiming root cause.

### 4. Monthly intake forecast

- Monthly submission intake series.
- Automatic ARIMA model selection.
- Six-month point forecasts and 80%/95% intervals.

The forecast is exploratory. Compare against seasonal-naive baselines and rolling-origin backtests before interpreting forecast performance.

## Files generated

| File | Contents |
|---|---|
| `01_rework_class_balance.csv` | Model target distribution |
| `02_model_status.txt` | Model status and feature definition |
| `03_model_cross_validation_metrics.csv` | Cross-validation metrics |
| `04_test_set_predictions.csv` | Held-out predictions and probabilities |
| `05_test_metrics.csv` | Held-out performance |
| `06_confusion_matrix.csv` | Classification errors |
| `07_variable_importance.csv` | Permutation importance |
| `08_turnaround_imr_chart_data.csv` | I-chart source data and signals |
| `09_turnaround_individuals_chart.png` | Individuals chart |
| `10_turnaround_moving_range_chart.png` | Moving Range chart |
| `11_validation_pareto.csv` | Validation breakdown |
| `12_rework_root_cause_exploration.csv` | Rework breakdown |
| `13_validation_error_pareto.png` | Validation errors by tool |
| `14_monthly_intake_forecast.csv` | Forecast and prediction intervals |
| `15_monthly_intake_forecast.png` | Forecast plot |
| `16_interpretation_and_limitations.txt` | Run metadata and caveats |

Some outputs are conditional. For example, the model is not fitted if the target has too few observations in either class.

## Analytical safeguards

- Never train on fields that are only known after the prediction point.
- Keep preprocessing inside resampling to avoid leakage.
- Preserve a final holdout and, preferably, use a time-based validation split for future deployment.
- Report class balance, ROC AUC, sensitivity, specificity and precision/recall rather than accuracy alone.
- Inspect calibration and subgroup performance.
- Treat feature importance as association, not causation.
- Do not automatically remove outliers or treat control-chart signals as proof of assignable cause.
- Do not use this synthetic-data portfolio model for regulated decisions.
