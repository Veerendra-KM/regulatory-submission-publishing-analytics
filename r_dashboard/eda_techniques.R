# Complete exploratory data analysis workflow for the regops PostgreSQL project
# Run from r_dashboard/: source("eda_techniques.R")
# This script reads one selected table and writes reproducible EDA outputs.

required_packages <- c(
  "DBI", "RPostgres", "dplyr", "tidyr", "ggplot2", "readr",
  "skimr", "janitor", "naniar", "DataExplorer", "GGally", "moments"
)
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages)) {
  stop("Install packages: install.packages(c(",
       paste(sprintf('"%s"', missing_packages), collapse = ", "), "))")
}

library(DBI)
library(dplyr)
library(tidyr)
library(ggplot2)

# Select the source table to explore.
DATASET_NAME <- "submissions"
OUTPUT_ROOT <- "eda_output"

connect_regops <- function() {
  needed <- c("PGHOST", "PGDATABASE", "PGUSER", "PGPASSWORD")
  absent <- needed[!nzchar(Sys.getenv(needed))]
  if (length(absent)) {
    stop("Set PostgreSQL environment variables: ", paste(absent, collapse = ", "))
  }
  DBI::dbConnect(
    RPostgres::Postgres(),
    host = Sys.getenv("PGHOST"),
    port = as.integer(Sys.getenv("PGPORT", "5432")),
    dbname = Sys.getenv("PGDATABASE"),
    user = Sys.getenv("PGUSER"),
    password = Sys.getenv("PGPASSWORD"),
    sslmode = Sys.getenv("PGSSLMODE", "prefer"),
    bigint = "integer"
  )
}

load_regops_table <- function(table_name) {
  allowed <- c("products", "authorities", "publishers", "submissions",
               "ectd_sequences", "validation_attempts", "publishing_tasks",
               "workflow_events")
  if (!table_name %in% allowed) stop("Unknown table: ", table_name)
  con <- connect_regops()
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbReadTable(con, DBI::Id(schema = "regops", table = table_name)) |>
    janitor::clean_names()
}

numeric_profile <- function(data) {
  vars <- names(data)[vapply(data, is.numeric, logical(1)) & !grepl("(^id$|_id$)", names(data), ignore.case = TRUE)]
  if (!length(vars)) return(tibble::tibble())
  dplyr::bind_rows(lapply(vars, function(v) {
    x <- data[[v]]
    x_ok <- x[is.finite(x)]
    tibble::tibble(
      variable = v,
      n = length(x_ok),
      missing_n = sum(is.na(x)),
      mean = if (length(x_ok)) mean(x_ok) else NA_real_,
      median = if (length(x_ok)) median(x_ok) else NA_real_,
      sd = if (length(x_ok) > 1) stats::sd(x_ok) else NA_real_,
      variance = if (length(x_ok) > 1) stats::var(x_ok) else NA_real_,
      minimum = if (length(x_ok)) min(x_ok) else NA_real_,
      q1 = if (length(x_ok)) unname(stats::quantile(x_ok, .25)) else NA_real_,
      q3 = if (length(x_ok)) unname(stats::quantile(x_ok, .75)) else NA_real_,
      maximum = if (length(x_ok)) max(x_ok) else NA_real_,
      iqr = if (length(x_ok)) stats::IQR(x_ok) else NA_real_,
      skewness = if (length(x_ok) >= 3) moments::skewness(x_ok) else NA_real_
    )
  }))
}

categorical_profile <- function(data) {
  vars <- names(data)[vapply(data, function(x) is.character(x) || is.factor(x), logical(1))]
  if (!length(vars)) return(tibble::tibble())
  dplyr::bind_rows(lapply(vars, function(v) {
    z <- as.character(data[[v]])
    tab <- sort(table(z, useNA = "no"), decreasing = TRUE)
    tibble::tibble(
      variable = v,
      records = length(z),
      missing_n = sum(is.na(z)),
      distinct_n = dplyr::n_distinct(z, na.rm = TRUE),
      most_common_value = if (length(tab)) names(tab)[1] else NA_character_,
      most_common_n = if (length(tab)) as.integer(tab[1]) else 0L
    )
  }))
}

outlier_profile <- function(data) {
  vars <- names(data)[vapply(data, is.numeric, logical(1)) & !grepl("(^id$|_id$)", names(data), ignore.case = TRUE)]
  if (!length(vars)) return(tibble::tibble())
  dplyr::bind_rows(lapply(vars, function(v) {
    x <- data[[v]]
    x <- x[is.finite(x)]
    if (length(x) < 4) return(NULL)
    qs <- stats::quantile(x, c(.25, .75), na.rm = TRUE)
    spread <- qs[2] - qs[1]
    low <- qs[1] - 1.5 * spread
    high <- qs[2] + 1.5 * spread
    tibble::tibble(
      variable = v, lower_fence = unname(low), upper_fence = unname(high),
      outlier_n = sum(x < low | x > high),
      outlier_pct = 100 * mean(x < low | x > high)
    )
  }))
}

run_eda <- function(data, dataset_name, output_root = OUTPUT_ROOT) {
  stopifnot(is.data.frame(data))
  safe_name <- gsub("[^A-Za-z0-9_-]", "_", dataset_name)
  out_dir <- file.path(output_root, safe_name)
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  # 1. Structure and overall profile
  structure_lines <- capture.output({
    cat("Rows:", nrow(data), " Columns:", ncol(data), "\n")
    str(data)
  })
  writeLines(structure_lines, file.path(out_dir, "01_structure.txt"))
  writeLines(capture.output(print(skimr::skim(data))), file.path(out_dir, "02_skim_profile.txt"))

  # 2. Data quality: missingness, completeness and exact duplicates
  missing_profile <- tibble::tibble(
    variable = names(data),
    data_type = vapply(data, function(x) class(x)[1], character(1)),
    missing_n = vapply(data, function(x) sum(is.na(x)), integer(1)),
    missing_pct = vapply(data, function(x) mean(is.na(x)) * 100, numeric(1)),
    distinct_n = vapply(data, function(x) dplyr::n_distinct(x, na.rm = TRUE), integer(1))
  ) |>
    arrange(desc(missing_pct))
  readr::write_csv(missing_profile, file.path(out_dir, "03_missingness.csv"))

  duplicate_summary <- tibble::tibble(
    rows = nrow(data),
    exact_duplicate_rows = sum(duplicated(data)),
    incomplete_rows = sum(!stats::complete.cases(data)),
    complete_rows = sum(stats::complete.cases(data))
  )
  readr::write_csv(duplicate_summary, file.path(out_dir, "04_duplicate_summary.csv"))

  # 3. Univariate analysis
  num_summary <- numeric_profile(data)
  cat_summary <- categorical_profile(data)
  readr::write_csv(num_summary, file.path(out_dir, "05_numeric_summary.csv"))
  readr::write_csv(cat_summary, file.path(out_dir, "06_categorical_summary.csv"))

  numeric_vars <- names(data)[vapply(data, is.numeric, logical(1)) & !grepl("(^id$|_id$)", names(data), ignore.case = TRUE)]
  for (v in numeric_vars) {
    p_hist <- ggplot(data, aes(x = .data[[v]])) +
      geom_histogram(bins = 30, fill = "#176B87", colour = "white", na.rm = TRUE) +
      labs(title = paste("Distribution:", v), x = v, y = "Frequency") +
      theme_minimal()
    ggsave(file.path(out_dir, paste0("hist_", v, ".png")),
           p_hist, width = 8, height = 5, dpi = 160)

    p_box <- ggplot(data, aes(y = .data[[v]])) +
      geom_boxplot(fill = "#2A9D8F", na.rm = TRUE) +
      labs(title = paste("Boxplot:", v), y = v) + theme_minimal()
    ggsave(file.path(out_dir, paste0("box_", v, ".png")),
           p_box, width = 6, height = 5, dpi = 160)

    p_density <- ggplot(data, aes(x = .data[[v]])) +
      geom_density(fill = "#A8DADC", alpha = .7, na.rm = TRUE) +
      labs(title = paste("Density:", v), x = v, y = "Density") +
      theme_minimal()
    ggsave(file.path(out_dir, paste0("density_", v, ".png")),
           p_density, width = 8, height = 5, dpi = 160)
  }

  categorical_vars <- names(data)[vapply(data, function(x) is.character(x) || is.factor(x), logical(1))]
  for (v in categorical_vars) {
    freq <- data |>
      filter(!is.na(.data[[v]])) |>
      count(category = as.character(.data[[v]]), sort = TRUE) |>
      slice_head(n = 30)
    p <- ggplot(freq, aes(reorder(category, n), n)) +
      geom_col(fill = "#176B87") + coord_flip() +
      labs(title = paste("Frequency:", v), x = v, y = "Count") +
      theme_minimal()
    ggsave(file.path(out_dir, paste0("frequency_", v, ".png")),
           p, width = 9, height = 6, dpi = 160)
  }

  # 4. Missingness visualization
  p_missing <- naniar::vis_miss(data, sort_miss = TRUE) +
    labs(title = paste("Missingness map:", dataset_name))
  ggsave(file.path(out_dir, "07_missingness_map.png"),
         p_missing, width = 10, height = 6, dpi = 160)

  # 5. Outlier screening: IQR fences flag records; they are not auto-deleted
  outliers <- outlier_profile(data)
  readr::write_csv(outliers, file.path(out_dir, "08_iqr_outlier_flags.csv"))

  # 6. Bivariate numeric analysis and correlation
  numeric_data <- data |> select(where(is.numeric)) |> select(-matches("(^id$|_id$)", ignore.case = TRUE))
  if (ncol(numeric_data) >= 2) {
    correlation <- stats::cor(numeric_data, use = "pairwise.complete.obs")
    readr::write_csv(as.data.frame(correlation) |> tibble::rownames_to_column("variable"),
                     file.path(out_dir, "09_correlation_matrix.csv"))
    corr_long <- as.data.frame(as.table(correlation))
    p_corr <- ggplot(corr_long, aes(Var1, Var2, fill = Freq)) +
      geom_tile() + geom_text(aes(label = sprintf("%.2f", Freq)), size = 3) +
      scale_fill_gradient2(limits = c(-1, 1)) +
      labs(title = "Pearson correlation matrix", x = NULL, y = NULL, fill = "r") +
      theme_minimal() +
      theme(axis.text.x = element_text(angle = 45, hjust = 1))
    ggsave(file.path(out_dir, "10_correlation_heatmap.png"),
           p_corr, width = 9, height = 8, dpi = 160)

    pair_vars <- names(numeric_data)[seq_len(min(8, ncol(numeric_data)))]
    if (length(pair_vars) >= 2) {
      p_pairs <- GGally::ggpairs(numeric_data[, pair_vars, drop = FALSE])
      ggsave(file.path(out_dir, "11_pairwise_relationships.png"),
             p_pairs, width = 12, height = 12, dpi = 130)
    }
  }

  # 7. Categorical cross-tabs, capped to avoid an explosion of output files
  if (length(categorical_vars) >= 2) {
    pairs <- utils::combn(head(categorical_vars, 6), 2, simplify = FALSE)
    for (pair in pairs) {
      tab <- janitor::tabyl(data, !!rlang::sym(pair[1]), !!rlang::sym(pair[2]))
      filename <- paste0("crosstab_", pair[1], "_", pair[2], ".csv")
      readr::write_csv(tab, file.path(out_dir, filename))
    }
  }

  # 8. Grouped descriptive summaries: each categorical variable vs numeric fields
  if (length(categorical_vars) && length(numeric_vars)) {
    for (g in head(categorical_vars, 6)) {
      grouped <- data |>
        group_by(group = as.character(.data[[g]])) |>
        summarise(
          records = n(),
          across(all_of(numeric_vars),
                 list(mean = ~mean(.x, na.rm = TRUE),
                      median = ~median(.x, na.rm = TRUE),
                      sd = ~sd(.x, na.rm = TRUE)),
                 .names = "{.col}_{.fn}"),
          .groups = "drop"
        )
      readr::write_csv(grouped, file.path(out_dir, paste0("grouped_by_", g, ".csv")))
    }
  }

  # 9. Automated HTML EDA report
  DataExplorer::create_report(
    data,
    output_file = file.path(out_dir, "complete_eda_report.html"),
    output_dir = out_dir,
    report_title = paste("Exploratory Data Analysis:", dataset_name),
    y = NULL,
    config = DataExplorer::configure_report(
      add_to = c("introduce", "plot_intro", "plot_missing", "plot_histogram",
                 "plot_density", "plot_bar", "plot_correlation",
                 "plot_boxplot", "plot_scatterplot")
    )
  )

  message("EDA completed. Outputs saved to: ", normalizePath(out_dir))
  invisible(list(
    output_dir = out_dir,
    numeric_summary = num_summary,
    categorical_summary = cat_summary,
    missingness = missing_profile,
    outliers = outliers,
    duplicates = duplicate_summary
  ))
}

# Load and explore the selected PostgreSQL table.
dataset <- load_regops_table(DATASET_NAME)
eda_results <- run_eda(dataset, DATASET_NAME)
