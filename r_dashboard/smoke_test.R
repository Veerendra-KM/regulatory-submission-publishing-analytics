# Renders every output of the Shiny app against the database and fails on any
# error. Run from r_dashboard/ with the PG* environment variables set.
library(shiny)

app_source <- readLines("app.R")
outputs <- unique(sub("^\\s*output\\$([a-z_]+) <- render.*", "\\1",
                      grep("^\\s*output\\$[a-z_]+ <- render", app_source, value = TRUE)))

testServer(".", {
  session$setInputs(status_filter = "All", authority_filter_value = "All",
                    product_filter_value = "All", eda_dataset = "submissions",
                    eda_numeric = character(0), eda_group = "current_status")
  if (!is.null(load_error())) stop("Data load failed: ", load_error())

  failures <- character(0)
  check <- function(id) {
    tryCatch({ output[[id]]; NULL },
             error = function(e) failures <<- c(failures, paste0(id, ": ", conditionMessage(e))))
  }
  # submissions has no numeric measures, so those two plots are checked below.
  for (id in setdiff(outputs, c("numeric_dist_plot", "correlation_plot"))) check(id)
  session$setInputs(eda_dataset = "validation_attempts", eda_numeric = "error_count",
                    eda_group = "validation_result")
  for (id in c("numeric_dist_plot", "correlation_plot", "outlier_table", "group_summary")) check(id)
  session$setInputs(authority_filter_value = sort(data_state()$authorities$authority_name)[1])
  for (id in c("kpi_row", "monthly_plot", "first_pass_plot", "rework_plot",
               "handover_kpis", "handover_step_plot", "handover_table")) check(id)

  # Filters that match nothing must give a message, not a crash.
  session$setInputs(received_range = as.Date(c("1900-01-01", "1900-01-02")))
  output$handover_kpis
  for (id in c("monthly_plot", "handover_step_plot")) {
    message <- tryCatch({ output[[id]]; "no message" }, error = conditionMessage)
    if (!grepl("match these filters", message)) failures <- c(failures, paste0(id, " (empty): ", message))
  }

  cat("Checked", length(outputs), "outputs\n")
  if (length(failures)) stop(paste(c("Failed outputs:", failures), collapse = "\n"))
  cat("All outputs rendered.\n")
})
