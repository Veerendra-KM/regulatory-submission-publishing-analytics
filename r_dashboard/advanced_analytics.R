# Advanced analytics: predictive modelling, process control and root-cause exploration
# Run from r_dashboard/: source("advanced_analytics.R")
# Uses only the synthetic training data in PostgreSQL schema regops.

required_packages <- c(
  "DBI", "RPostgres", "dplyr", "tidyr", "ggplot2", "readr",
  "lubridate", "rsample", "recipes", "parsnip", "workflows",
  "yardstick", "tune", "ranger", "forecast"
)
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages)) {
  stop("Install packages: install.packages(c(",
       paste(sprintf('"%s"', missing_packages), collapse = ", "), "))")
}

library(DBI)
library(RPostgres)
library(dplyr)
library(tidyr)
library(ggplot2)
library(lubridate)

set.seed(20261208)
OUT <- "advanced_analytics_output"
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)

connect_regops <- function() {
  needed <- c("PGHOST", "PGDATABASE", "PGUSER", "PGPASSWORD")
  absent <- needed[!nzchar(Sys.getenv(needed))]
  if (length(absent)) stop("Set PostgreSQL environment variables: ", paste(absent, collapse = ", "))
  dbConnect(
    RPostgres::Postgres(),
    host = Sys.getenv("PGHOST"),
    port = as.integer(Sys.getenv("PGPORT", "5432")),
    dbname = Sys.getenv("PGDATABASE"),
    user = Sys.getenv("PGUSER"),
    password = Sys.getenv("PGPASSWORD"),
    sslmode = Sys.getenv("PGSSLMODE", "prefer")
  )
}

local({
con <- connect_regops()
on.exit(dbDisconnect(con), add = TRUE)
read_regops <- function(tbl) dbReadTable(con, Id(schema = "regops", table = tbl))

submissions <- read_regops("submissions")
products <- read_regops("products")
authorities <- read_regops("authorities")
publishers <- read_regops("publishers")
sequences <- read_regops("ectd_sequences")
validations <- read_regops("validation_attempts")
tasks <- read_regops("publishing_tasks")

# ---------------------------------------------------------------------------
# 1. Predictive modelling: identify tasks associated with rework.
# Target: whether a task record has rework_count > 0.
# Excludes identifiers and post-outcome fields to reduce leakage.
# This is an exploratory synthetic-data model, not an operational risk score.
# ---------------------------------------------------------------------------

model_data <- tasks |>
  # Rework can only happen once a task has started.
  filter(task_status %in% c("Completed", "In Progress", "Blocked")) |>
  left_join(sequences, by = "sequence_id") |>
  left_join(submissions, by = "submission_id") |>
  left_join(authorities |> select(authority_id, authority_region = region),
            by = "authority_id") |>
  left_join(publishers |> select(publisher_id, publisher_team = team,
                                 publisher_experience_years = experience_years),
            by = c("assigned_to" = "publisher_id")) |>
  transmute(
    rework_flag = factor(if_else(rework_count > 0, "Yes", "No"),
                         levels = c("Yes", "No")),
    task_name, priority, publisher_team, publisher_experience_years,
    sequence_type, lifecycle_operation, publishing_tool,
    authority_region, submission_type
  ) |>
  filter(complete.cases(rework_flag))

class_counts <- model_data |> count(rework_flag)
readr::write_csv(class_counts, file.path(OUT, "01_rework_class_balance.csv"))

if (nrow(class_counts) < 2 || any(class_counts$n < 5)) {
  writeLines(
    c("Predictive model not fitted.",
      "The target needs at least two classes and at least five rows in each class.",
      "Inspect 01_rework_class_balance.csv and collect more representative observations."),
    file.path(OUT, "02_model_status.txt")
  )
} else {
  split <- rsample::initial_split(model_data, prop = 0.80, strata = rework_flag)
  train_data <- rsample::training(split)
  test_data <- rsample::testing(split)

  rec <- recipes::recipe(rework_flag ~ ., data = train_data) |>
    recipes::step_unknown(recipes::all_nominal_predictors()) |>
    recipes::step_novel(recipes::all_nominal_predictors()) |>
    recipes::step_dummy(recipes::all_nominal_predictors()) |>
    recipes::step_zv(recipes::all_predictors())

  rf <- parsnip::rand_forest(trees = 500, min_n = 5) |>
    parsnip::set_engine("ranger", importance = "permutation",
                        probability = TRUE, seed = 20261208) |>
    parsnip::set_mode("classification")

  wf <- workflows::workflow() |> workflows::add_recipe(rec) |> workflows::add_model(rf)

  folds <- rsample::vfold_cv(train_data, v = 5, strata = rework_flag)
  cv <- tune::fit_resamples(
    wf, resamples = folds,
    metrics = yardstick::metric_set(yardstick::roc_auc, yardstick::accuracy),
    control = tune::control_resamples(save_pred = TRUE)
  )
  cv_metrics <- tune::collect_metrics(cv)
  readr::write_csv(cv_metrics, file.path(OUT, "03_model_cross_validation_metrics.csv"))

  final_fit <- workflows::fit(wf, data = train_data)
  probabilities <- predict(final_fit, new_data = test_data, type = "prob")
  classes <- predict(final_fit, new_data = test_data, type = "class")
  predictions <- bind_cols(test_data |> select(rework_flag), probabilities, classes)
  readr::write_csv(predictions, file.path(OUT, "04_test_set_predictions.csv"))

  test_metrics <- dplyr::bind_rows(
    yardstick::roc_auc(predictions, truth = rework_flag, .pred_Yes),
    yardstick::accuracy(predictions, truth = rework_flag, estimate = .pred_class),
    yardstick::sens(predictions, truth = rework_flag, estimate = .pred_class),
    yardstick::spec(predictions, truth = rework_flag, estimate = .pred_class)
  )
  readr::write_csv(test_metrics, file.path(OUT, "05_test_metrics.csv"))
  readr::write_csv(
    as.data.frame(yardstick::conf_mat(predictions, truth = rework_flag,
                                      estimate = .pred_class)$table),
    file.path(OUT, "06_confusion_matrix.csv")
  )

  fitted_engine <- workflows::extract_fit_parsnip(final_fit)$fit
  importance <- ranger::importance(fitted_engine)
  importance_tbl <- tibble::tibble(
    feature = names(importance), importance = as.numeric(importance)
  ) |> arrange(desc(importance))
  readr::write_csv(importance_tbl, file.path(OUT, "07_variable_importance.csv"))

  writeLines(
    c("Model: random forest classifier",
      "Target: rework_flag (rework_count > 0)",
      "Split: stratified 80% training / 20% held-out test",
      "Validation: 5-fold cross-validation on training data",
      "Predictors: task type, priority, publisher team and experience, sequence type, lifecycle operation, publishing tool, authority region, submission type",
      "Excluded: row identifiers, dates after task outcome, completion status and rework_count itself",
      "Interpretation: association is not causation; assess class balance, calibration, temporal stability and external validity before any real-world use."),
    file.path(OUT, "02_model_status.txt")
  )
}

# ---------------------------------------------------------------------------
# 2. Statistical process control: Individuals / Moving Range chart.
# Measure: planned-to-published elapsed calendar days, by sequence.
# This synthetic data is generated and must not be treated as a validated
# stable process baseline. Control limits are exploratory only.
# ---------------------------------------------------------------------------

turnaround <- sequences |>
  filter(!is.na(planned_date), !is.na(published_date)) |>
  mutate(turnaround_days = as.numeric(published_date - planned_date)) |>
  arrange(published_date) |>
  filter(is.finite(turnaround_days))

if (nrow(turnaround) >= 2) {
  x <- turnaround$turnaround_days
  moving_range <- abs(diff(x))
  x_bar <- mean(x)
  mr_bar <- mean(moving_range)
  sigma_within <- mr_bar / 1.128
  ucl_x <- x_bar + 3 * sigma_within
  lcl_x <- max(0, x_bar - 3 * sigma_within)
  ucl_mr <- 3.267 * mr_bar

  spc <- turnaround |>
    mutate(
      observation = row_number(),
      centre_line = x_bar,
      ucl = ucl_x,
      lcl = lcl_x,
      outside_limits = turnaround_days > ucl_x | turnaround_days < lcl_x
    )
  readr::write_csv(spc, file.path(OUT, "08_turnaround_imr_chart_data.csv"))

  p_x <- ggplot(spc, aes(observation, turnaround_days)) +
    geom_line() + geom_point(aes(colour = outside_limits)) +
    geom_hline(yintercept = x_bar, linetype = "solid") +
    geom_hline(yintercept = ucl_x, linetype = "dashed") +
    geom_hline(yintercept = lcl_x, linetype = "dashed") +
    labs(title = "Individuals chart: publishing turnaround",
         x = "Sequence ordered by published date", y = "Calendar days",
         colour = "Outside limits") +
    theme_minimal()
  ggsave(file.path(OUT, "09_turnaround_individuals_chart.png"),
         p_x, width = 10, height = 6, dpi = 160)

  mr_tbl <- tibble::tibble(
    observation = seq_along(moving_range),
    moving_range = moving_range,
    centre_line = mr_bar,
    ucl = ucl_mr
  )
  p_mr <- ggplot(mr_tbl, aes(observation, moving_range)) +
    geom_line() + geom_point() +
    geom_hline(yintercept = mr_bar) +
    geom_hline(yintercept = ucl_mr, linetype = "dashed") +
    labs(title = "Moving range chart", x = "Observation", y = "Moving range") +
    theme_minimal()
  ggsave(file.path(OUT, "10_turnaround_moving_range_chart.png"),
         p_mr, width = 10, height = 6, dpi = 160)
} else {
  writeLines("Insufficient completed publishing observations for an I-MR chart.",
             file.path(OUT, "08_spc_status.txt"))
}

# ---------------------------------------------------------------------------
# 3. Root-cause exploration: Pareto-style descriptive breakdowns.
# These identify where to investigate, not proven causes.
# ---------------------------------------------------------------------------

validation_detail <- validations |>
  left_join(sequences |> select(sequence_id, submission_id), by = "sequence_id") |>
  left_join(submissions |> select(submission_id, authority_id, submission_type),
            by = "submission_id") |>
  left_join(authorities |> select(authority_id, authority_name, region),
            by = "authority_id")

validation_pareto <- validation_detail |>
  group_by(validation_tool, validation_profile, authority_name) |>
  summarise(
    attempts = n(),
    failed_attempts = sum(validation_result == "Failed"),
    errors = sum(error_count, na.rm = TRUE),
    warnings = sum(warning_count, na.rm = TRUE),
    .groups = "drop"
  ) |>
  arrange(desc(errors), desc(warnings))
readr::write_csv(validation_pareto, file.path(OUT, "11_validation_pareto.csv"))

rework_pareto <- tasks |>
  left_join(sequences |> select(sequence_id, submission_id), by = "sequence_id") |>
  left_join(submissions |> select(submission_id, authority_id, submission_type),
            by = "submission_id") |>
  left_join(authorities |> select(authority_id, authority_name), by = "authority_id") |>
  group_by(task_name, priority, authority_name, submission_type) |>
  summarise(
    task_records = n(),
    rework_records = sum(rework_count > 0),
    total_rework = sum(rework_count),
    rework_pct = 100 * mean(rework_count > 0),
    .groups = "drop"
  ) |>
  arrange(desc(total_rework))
readr::write_csv(rework_pareto, file.path(OUT, "12_rework_root_cause_exploration.csv"))

p_pareto <- validation_pareto |>
  group_by(validation_tool) |>
  summarise(errors = sum(errors), .groups = "drop") |>
  arrange(desc(errors)) |>
  mutate(cumulative_pct = 100 * cumsum(errors) / sum(errors))
if (nrow(p_pareto) > 0 && sum(p_pareto$errors) > 0) {
  p <- ggplot(p_pareto, aes(reorder(validation_tool, errors), errors)) +
    geom_col(fill = "#176B87") + coord_flip() +
    labs(title = "Validation errors by tool", x = NULL, y = "Error count") +
    theme_minimal()
  ggsave(file.path(OUT, "13_validation_error_pareto.png"),
         p, width = 9, height = 6, dpi = 160)
}

# ---------------------------------------------------------------------------
# 4. Monthly submission intake forecast (exploratory).
# Forecasts are meaningful only with adequate, representative time history.
# ---------------------------------------------------------------------------

monthly <- submissions |>
  mutate(month = floor_date(received_date, "month")) |>
  count(month, name = "submissions") |>
  arrange(month)

if (nrow(monthly) >= 18) {
  start_year <- year(min(monthly$month))
  start_month <- month(min(monthly$month))
  intake_ts <- ts(monthly$submissions, start = c(start_year, start_month),
                  frequency = 12)
  forecast_fit <- forecast::auto.arima(intake_ts)
  forecast_result <- forecast::forecast(forecast_fit, h = 6, level = c(80, 95))
  forecast_tbl <- tibble::tibble(
    forecast_month = seq(max(monthly$month) %m+% months(1), by = "month", length.out = 6),
    point_forecast = as.numeric(forecast_result$mean),
    lower_80 = as.numeric(forecast_result$lower[, "80%"]),
    upper_80 = as.numeric(forecast_result$upper[, "80%"]),
    lower_95 = as.numeric(forecast_result$lower[, "95%"]),
    upper_95 = as.numeric(forecast_result$upper[, "95%"])
  )
  readr::write_csv(forecast_tbl, file.path(OUT, "14_monthly_intake_forecast.csv"))
  png(file.path(OUT, "15_monthly_intake_forecast.png"), width = 1200, height = 700)
  plot(forecast_result, main = "Exploratory monthly submission intake forecast")
  dev.off()
} else {
  writeLines("At least 18 monthly observations are recommended for this demonstration forecast.",
             file.path(OUT, "14_forecast_status.txt"))
}

# ---------------------------------------------------------------------------
# 5. Reproducibility and limitations report
# ---------------------------------------------------------------------------

writeLines(
  c(
    "ADVANCED ANALYTICS RUN SUMMARY",
    paste("Generated:", Sys.time()),
    paste("Submission rows:", nrow(submissions)),
    paste("Sequence rows:", nrow(sequences)),
    paste("Validation attempts:", nrow(validations)),
    paste("Publishing task rows:", nrow(tasks)),
    "",
    "Interpretation and governance:",
    "- The database is synthetic, repeatable training data.",
    "- The rework classifier predicts a synthetic label and is not an operational decision tool.",
    "- Cross-validation and held-out metrics are estimates, not guarantees of future performance.",
    "- Review class balance, precision/recall, calibration, subgroup performance and temporal validation.",
    "- I-MR limits require a stable, consistently measured process; investigate signals rather than automatically changing the process.",
    "- Pareto breakdowns show concentration and association, not causality.",
    "- Forecasts should be compared with seasonal-naive baselines and evaluated on a rolling-origin holdout before use.",
    "- No output is validated for GxP, regulatory submission or quality decision-making."
  ),
  file.path(OUT, "16_interpretation_and_limitations.txt")
)

message("Advanced analytics outputs written to: ", normalizePath(OUT))
})
