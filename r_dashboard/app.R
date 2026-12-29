# Regulatory Submission & eCTD Publishing Analytics
# Run from this directory with: shiny::runApp()
# Configure PostgreSQL using PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD.

required_packages <- c(
  "shiny", "bslib", "DBI", "RPostgres", "dplyr", "tidyr",
  "ggplot2", "plotly", "DT", "skimr", "scales", "lubridate", "bsicons"
)
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages)) {
  stop(
    "Install required packages first: install.packages(c(",
    paste(sprintf('"%s"', missing_packages), collapse = ", "),
    "))"
  )
}

library(shiny)
library(bslib)
library(DBI)
library(dplyr)
library(tidyr)
library(ggplot2)
library(plotly)
library(DT)

theme_set(theme_minimal(base_size = 13))

table_names <- c(
  "products", "authorities", "publishers", "submissions",
  "ectd_sequences", "validation_attempts", "publishing_tasks",
  "workflow_events", "dataset_info", "validation_errors",
  "validation_error_codes"
)

connect_db <- function() {
  required_env <- c("PGHOST", "PGDATABASE", "PGUSER", "PGPASSWORD")
  absent <- required_env[!nzchar(Sys.getenv(required_env))]
  if (length(absent)) {
    stop(
      "Missing PostgreSQL environment variables: ",
      paste(absent, collapse = ", "),
      ". See README.md in this folder."
    )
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

load_project_data <- function() {
  con <- connect_db()
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  exists <- DBI::dbExistsTable(con, DBI::Id(schema = "regops", table = "submissions"))
  if (!exists) stop("Schema regops was not found. Run database/regulatory_analytics_project.sql first.")
  stats::setNames(
    lapply(table_names, function(nm) {
      DBI::dbReadTable(con, DBI::Id(schema = "regops", table = nm))
    }),
    table_names
  )
}

safe_divide <- function(x, y) ifelse(y == 0, NA_real_, x / y)

make_overview <- function(d) {
  d$submissions |>
    left_join(d$products, by = "product_id") |>
    left_join(d$authorities, by = "authority_id") |>
    left_join(
      d$publishers |> rename(lead_publisher_id = publisher_id,
                             lead_publisher = publisher_name),
      by = "lead_publisher_id"
    )
}

ui <- page_sidebar(
  title = "Regulatory Submission & eCTD Publishing Analytics",
  sidebar = sidebar(
    width = 285,
    h5("Dashboard filters"),
    uiOutput("authority_filter"),
    uiOutput("product_filter"),
    selectInput(
      "status_filter", "Submission status",
      choices = c("All", "New", "In Progress", "QC", "Publishing",
                  "Validation", "Ready to Submit", "Submitted",
                  "Acknowledged", "On Hold", "Cancelled"),
      selected = "All"
    ),
    dateRangeInput("received_range", "Received date range"),
    actionButton("refresh", "Refresh data", class = "btn-primary"),
    hr(),
    tags$small("Source: PostgreSQL regops schema"),
    tags$small("Synthetic training data only. Not for regulatory decisions.")
  ),
  theme = bs_theme(version = 5, bootswatch = "flatly"),
  navset_tab(
    nav_panel(
      "Executive overview",
      br(),
      uiOutput("kpi_row"),
      layout_columns(
        card(card_header("Monthly submission intake"), plotlyOutput("monthly_plot", height = 300)),
        card(card_header("Submission status"), plotlyOutput("status_plot", height = 300)),
        col_widths = c(8, 4)
      ),
      layout_columns(
        card(card_header("Submissions by authority"), plotlyOutput("authority_plot", height = 320)),
        card(card_header("Timeliness of submitted work"), plotlyOutput("timeliness_plot", height = 320)),
        col_widths = c(6, 6)
      ),
      card(card_header("Filtered submission register"), DTOutput("submission_table"))
    ),
    nav_panel(
      "eCTD lifecycle",
      br(),
      layout_columns(
        card(card_header("Sequences by status"), plotlyOutput("sequence_status_plot", height = 300)),
        card(card_header("Lifecycle operations"), plotlyOutput("lifecycle_plot", height = 300)),
        col_widths = c(6, 6)
      ),
      layout_columns(
        card(card_header("Planned-to-published duration"), plotlyOutput("publish_duration_plot", height = 300)),
        card(card_header("Transmission and acknowledgement"), plotlyOutput("milestone_plot", height = 300)),
        col_widths = c(6, 6)
      ),
      card(card_header("Sequence register"), DTOutput("sequence_table"))
    ),
    nav_panel(
      "Validation quality",
      br(),
      uiOutput("validation_kpis"),
      layout_columns(
        card(card_header("First-attempt validation outcome by authority"), plotlyOutput("first_pass_plot", height = 320)),
        card(card_header("Validation outcomes"), plotlyOutput("validation_outcome_plot", height = 320)),
        col_widths = c(7, 5)
      ),
      layout_columns(
        card(card_header("Errors and warnings by validation tool"), plotlyOutput("error_tool_plot", height = 320)),
        card(card_header("Validation attempts per sequence"), plotlyOutput("attempts_plot", height = 320)),
        col_widths = c(7, 5)
      ),
      card(card_header("Validation errors by type"), plotlyOutput("error_type_plot", height = 320)),
      card(card_header("Validation attempt detail"), DTOutput("validation_table"))
    ),
    nav_panel(
      "Publishing productivity",
      br(),
      uiOutput("productivity_kpis"),
      layout_columns(
        card(card_header("Open tasks by publisher"), plotlyOutput("publisher_workload_plot", height = 320)),
        card(card_header("Task status mix"), plotlyOutput("task_status_plot", height = 320)),
        col_widths = c(7, 5)
      ),
      layout_columns(
        card(card_header("Rework by task type"), plotlyOutput("rework_plot", height = 320)),
        card(card_header("Overdue tasks by priority"), plotlyOutput("overdue_plot", height = 320)),
        col_widths = c(6, 6)
      ),
      card(card_header("Publishing task register"), DTOutput("task_table"))
    ),
    nav_panel(
      "Handovers",
      br(),
      p("Wait from one task's completion to the next task's start in the same sequence. Working hours are Monday to Friday, 09:00 to 17:00, without public holidays."),
      uiOutput("handover_kpis"),
      layout_columns(
        card(card_header("Median wait by handover (working hours)"), plotlyOutput("handover_step_plot", height = 320)),
        card(card_header("Median wait by priority (working hours)"), plotlyOutput("handover_priority_plot", height = 320)),
        col_widths = c(7, 5)
      ),
      card(card_header("Handover summary"), DTOutput("handover_table"))
    ),
    nav_panel(
      "Data exploration",
      br(),
      p("Explore the selected source table. Profiling, missingness, duplicates, distributions, outliers, correlations and grouped summaries are calculated from the loaded data."),
      layout_columns(
        card(
          card_header("Dataset and variable selection"),
          uiOutput("dataset_selector"),
          uiOutput("variable_selector"),
          uiOutput("group_selector")
        ),
        card(card_header("Dataset structure"), verbatimTextOutput("structure_text")),
        col_widths = c(4, 8)
      ),
      layout_columns(
        card(card_header("Dataset profile"), verbatimTextOutput("skim_text")),
        card(card_header("Missing values by column"), DTOutput("missing_table")),
        col_widths = c(6, 6)
      ),
      layout_columns(
        card(card_header("Numeric distribution"), plotlyOutput("numeric_dist_plot", height = 320)),
        card(card_header("Categorical frequency"), plotlyOutput("categorical_plot", height = 320)),
        col_widths = c(6, 6)
      ),
      layout_columns(
        card(card_header("Correlation matrix"), plotOutput("correlation_plot", height = 380)),
        card(card_header("IQR outlier flags"), DTOutput("outlier_table")),
        col_widths = c(6, 6)
      ),
      card(card_header("Grouped descriptive summary"), DTOutput("group_summary")),
      card(card_header("Duplicate row check"), verbatimTextOutput("duplicate_text"))
    )
  )
)

server <- function(input, output, session) {
  data_state <- reactiveVal(NULL)
  load_error <- reactiveVal(NULL)

  observeEvent(TRUE, {
    tryCatch({
      data_state(load_project_data())
      load_error(NULL)
    }, error = function(e) {
      load_error(conditionMessage(e))
    })
  }, once = TRUE)

  observeEvent(input$refresh, {
    tryCatch({
      data_state(load_project_data())
      load_error(NULL)
      showNotification("Data refreshed from PostgreSQL.", type = "message")
    }, error = function(e) {
      load_error(conditionMessage(e))
      showNotification(conditionMessage(e), type = "error", duration = NULL)
    })
  })

  observe({
    if (!is.null(load_error())) {
      showNotification(paste("Database connection:", load_error()),
                       type = "error", duration = NULL)
    }
  })

  raw_data <- reactive({
    req(data_state())
    data_state()
  })

  overview_all <- reactive(make_overview(raw_data()))

  output$authority_filter <- renderUI({
    req(data_state())
    selectInput("authority_filter_value", "Authority",
      choices = c("All", sort(unique(data_state()$authorities$authority_name))),
      selected = "All"
    )
  })

  output$product_filter <- renderUI({
    req(data_state())
    selectInput("product_filter_value", "Product",
      choices = c("All", sort(unique(data_state()$products$product_name))),
      selected = "All"
    )
  })

  filtered_submissions <- reactive({
    x <- overview_all()
    if (!is.null(input$authority_filter_value) && input$authority_filter_value != "All") {
      x <- x |> filter(authority_name == input$authority_filter_value)
    }
    if (!is.null(input$product_filter_value) && input$product_filter_value != "All") {
      x <- x |> filter(product_name == input$product_filter_value)
    }
    if (!is.null(input$status_filter) && input$status_filter != "All") {
      x <- x |> filter(current_status == input$status_filter)
    }
    if (!is.null(input$received_range) && length(input$received_range) == 2) {
      x <- x |> filter(received_date >= input$received_range[1],
                       received_date <= input$received_range[2])
    }
    x
  })

  observeEvent(data_state(), {
    x <- data_state()$submissions$received_date
    updateDateRangeInput(session, "received_range",
      start = min(x, na.rm = TRUE), end = max(x, na.rm = TRUE),
      min = min(x, na.rm = TRUE), max = max(x, na.rm = TRUE)
    )
  }, ignoreInit = FALSE)

  filtered_sequences <- reactive({
    raw_data()$ectd_sequences |>
      filter(submission_id %in% filtered_submissions()$submission_id)
  })

  filtered_validation_attempts <- reactive({
    raw_data()$validation_attempts |>
      filter(sequence_id %in% filtered_sequences()$sequence_id)
  })

  filtered_tasks <- reactive({
    raw_data()$publishing_tasks |>
      filter(sequence_id %in% filtered_sequences()$sequence_id)
  })

  output$kpi_row <- renderUI({
    x <- filtered_submissions()
    n <- nrow(x)
    submitted <- sum(!is.na(x$submitted_date))
    on_time <- sum(!is.na(x$submitted_date) & x$submitted_date <= x$target_date, na.rm = TRUE)
    late <- sum(!is.na(x$submitted_date) & x$submitted_date > x$target_date, na.rm = TRUE)
    first <- filtered_validation_attempts() |>
      arrange(sequence_id, attempt_number) |>
      group_by(sequence_id) |> slice_head(n = 1) |> ungroup()
    pass_rate <- safe_divide(
      sum(first$validation_result %in% c("Passed", "Passed with Warnings")),
      nrow(first)
    ) * 100
    task_scope <- filtered_tasks()
    open_tasks <- sum(task_scope$task_status %in% c("Not Started", "In Progress", "Blocked"))
    overdue_tasks <- sum(
      task_scope$task_status %in% c("Not Started", "In Progress", "Blocked") &
        task_scope$due_date < raw_data()$dataset_info$as_of_date, na.rm = TRUE
    )
    layout_column_wrap(
      width = "200px",
      value_box("Submissions", scales::comma(n)),
      value_box("Submitted", scales::comma(submitted)),
      value_box("On-time rate", ifelse(is.na(safe_divide(on_time, on_time + late)), "N/A",
                                       scales::percent(safe_divide(on_time, on_time + late), accuracy = 0.1))),
      value_box("First-pass validation", ifelse(is.na(pass_rate), "N/A", paste0(round(pass_rate, 1), "%"))),
      value_box("Open tasks", scales::comma(open_tasks)),
      value_box("Overdue tasks", scales::comma(overdue_tasks))
    )
  })

  output$monthly_plot <- renderPlotly({
    x <- filtered_submissions() |> mutate(month = lubridate::floor_date(received_date, "month")) |>
      count(month)
    validate(need(nrow(x) > 0, "No submissions match these filters."))
    p <- ggplot(x, aes(month, n, group = 1, text = paste("Month:", month, "<br>Submissions:", n))) +
      geom_line(linewidth = 1, colour = "#176B87") + geom_point(size = 2, colour = "#176B87") +
      scale_y_continuous(labels = scales::comma) +
      labs(x = NULL, y = "Submissions", title = NULL)
    ggplotly(p, tooltip = "text")
  })

  output$status_plot <- renderPlotly({
    x <- filtered_submissions() |> count(current_status, sort = TRUE)
    p <- ggplot(x, aes(reorder(current_status, n), n, fill = current_status,
                       text = paste(current_status, n))) +
      geom_col() + coord_flip() + theme(legend.position = "none") +
      labs(x = NULL, y = "Submission count") +
      scale_y_continuous(labels = scales::comma)
    ggplotly(p, tooltip = "text")
  })

  output$authority_plot <- renderPlotly({
    x <- filtered_submissions() |> count(authority_name, sort = TRUE)
    p <- ggplot(x, aes(reorder(authority_name, n), n,
                       text = paste(authority_name, n))) +
      geom_col(fill = "#176B87") + coord_flip() +
      labs(x = NULL, y = "Submissions")
    ggplotly(p, tooltip = "text")
  })

  output$timeliness_plot <- renderPlotly({
    x <- filtered_submissions() |> filter(!is.na(submitted_date)) |>
      mutate(timeliness = if_else(submitted_date <= target_date, "On time", "Late")) |>
      count(authority_name, timeliness)
    p <- ggplot(x, aes(authority_name, n, fill = timeliness,
                       text = paste(authority_name, timeliness, n))) +
      geom_col() + coord_flip() + labs(x = NULL, y = "Submitted records", fill = NULL)
    ggplotly(p, tooltip = "text")
  })

  output$submission_table <- renderDT({
    filtered_submissions() |>
      select(submission_ref, product_name, authority_name, submission_type,
             current_status, received_date, target_date, submitted_date) |>
      datatable(options = list(pageLength = 10, scrollX = TRUE), filter = "top")
  })

  output$sequence_status_plot <- renderPlotly({
    x <- filtered_sequences() |> count(sequence_status)
    ggplotly(ggplot(x, aes(sequence_status, n, fill = sequence_status)) +
      geom_col() + coord_flip() + theme(legend.position = "none") +
      labs(x = NULL, y = "Sequences"))
  })

  output$lifecycle_plot <- renderPlotly({
    x <- filtered_sequences() |> count(lifecycle_operation, sort = TRUE)
    ggplotly(ggplot(x, aes(reorder(lifecycle_operation, n), n)) +
      geom_col(fill = "#2A9D8F") + coord_flip() + labs(x = NULL, y = "Sequences"))
  })

  output$publish_duration_plot <- renderPlotly({
    x <- filtered_sequences() |>
      filter(!is.na(planned_date), !is.na(published_date)) |>
      mutate(days = as.numeric(published_date - planned_date))
    p <- ggplot(x, aes(days)) + geom_histogram(bins = 20, fill = "#176B87") +
      labs(x = "Days from planned to published", y = "Sequence count")
    ggplotly(p)
  })

  output$milestone_plot <- renderPlotly({
    s <- filtered_sequences()
    x <- tibble(
      milestone = factor(c("Published", "Transmitted", "Acknowledged"),
                         levels = c("Published", "Transmitted", "Acknowledged")),
      count = c(sum(!is.na(s$published_date)), sum(!is.na(s$transmitted_date)),
                sum(!is.na(s$acknowledgement_date)))
    )
    ggplotly(ggplot(x, aes(milestone, count, fill = milestone)) +
      geom_col() + theme(legend.position = "none") + labs(x = NULL, y = "Sequences"))
  })

  output$sequence_table <- renderDT({
    filtered_sequences() |>
      datatable(options = list(pageLength = 10, scrollX = TRUE), filter = "top")
  })

  first_validation <- reactive({
    filtered_validation_attempts() |>
      arrange(sequence_id, attempt_number, validation_date) |>
      group_by(sequence_id) |> slice_head(n = 1) |> ungroup() |>
      left_join(filtered_sequences(), by = "sequence_id") |>
      left_join(filtered_submissions() |> select(submission_id, authority_id), by = "submission_id") |>
      left_join(raw_data()$authorities, by = "authority_id")
  })

  output$validation_kpis <- renderUI({
    x <- first_validation()
    rate <- safe_divide(sum(x$validation_result %in% c("Passed", "Passed with Warnings")),
                        nrow(x))
    layout_columns(
      value_box("Sequences with validation", scales::comma(nrow(x))),
      value_box("First-pass rate", ifelse(is.na(rate), "N/A", scales::percent(rate, accuracy = 0.1))),
      value_box("Failed first attempts", sum(x$validation_result == "Failed", na.rm = TRUE)),
      value_box("Validation attempts", scales::comma(nrow(filtered_validation_attempts())))
    )
  })

  output$first_pass_plot <- renderPlotly({
    x <- first_validation() |> group_by(authority_name) |>
      summarise(rate = mean(validation_result %in% c("Passed", "Passed with Warnings")),
                n = n(), .groups = "drop")
    p <- ggplot(x, aes(reorder(authority_name, rate), rate,
                       text = paste(authority_name, scales::percent(rate), "n =", n))) +
      geom_col(fill = "#2A9D8F") + coord_flip() +
      scale_y_continuous(labels = scales::percent) +
      labs(x = NULL, y = "First-attempt pass rate")
    ggplotly(p, tooltip = "text")
  })

  output$validation_outcome_plot <- renderPlotly({
    x <- first_validation() |> count(validation_result)
    ggplotly(ggplot(x, aes(validation_result, n, fill = validation_result)) +
      geom_col() + coord_flip() + theme(legend.position = "none") +
      labs(x = NULL, y = "Sequences"))
  })

  output$error_tool_plot <- renderPlotly({
    x <- filtered_validation_attempts() |>
      group_by(validation_tool) |>
      summarise(errors = sum(error_count), warnings = sum(warning_count), .groups = "drop") |>
      pivot_longer(c(errors, warnings), names_to = "issue_type", values_to = "count")
    ggplotly(ggplot(x, aes(validation_tool, count, fill = issue_type)) +
      geom_col(position = "dodge") + coord_flip() + labs(x = NULL, y = "Issue count"))
  })

  output$attempts_plot <- renderPlotly({
    x <- filtered_validation_attempts() |> count(sequence_id, name = "attempts") |>
      count(attempts, name = "sequences")
    ggplotly(ggplot(x, aes(factor(attempts), sequences)) +
      geom_col(fill = "#176B87") + labs(x = "Attempts per sequence", y = "Sequences"))
  })

  output$error_type_plot <- renderPlotly({
    x <- raw_data()$validation_errors |>
      filter(validation_id %in% filtered_validation_attempts()$validation_id) |>
      count(error_code) |>
      left_join(raw_data()$validation_error_codes, by = "error_code")
    ggplotly(ggplot(x, aes(reorder(description, n), n)) +
      geom_col(fill = "#176B87") + coord_flip() + labs(x = NULL, y = "Errors"))
  })

  output$validation_table <- renderDT({
    filtered_validation_attempts() |>
      datatable(options = list(pageLength = 10, scrollX = TRUE), filter = "top")
  })

  task_data <- reactive({
    filtered_tasks() |>
      left_join(raw_data()$publishers, by = c("assigned_to" = "publisher_id"))
  })

  output$productivity_kpis <- renderUI({
    x <- task_data()
    open <- sum(x$task_status %in% c("Not Started", "In Progress", "Blocked"))
    overdue <- sum(x$task_status %in% c("Not Started", "In Progress", "Blocked") &
                     x$due_date < raw_data()$dataset_info$as_of_date, na.rm = TRUE)
    completed <- sum(x$task_status == "Completed")
    layout_columns(
      value_box("Total tasks", scales::comma(nrow(x))),
      value_box("Completed", scales::comma(completed)),
      value_box("Open tasks", scales::comma(open)),
      value_box("Overdue tasks", scales::comma(overdue))
    )
  })

  output$publisher_workload_plot <- renderPlotly({
    x <- task_data() |> filter(task_status %in% c("Not Started", "In Progress", "Blocked")) |>
      count(publisher_name, sort = TRUE)
    p <- ggplot(x, aes(reorder(publisher_name, n), n,
                       text = paste(publisher_name, "Open tasks:", n))) +
      geom_col(fill = "#176B87") + coord_flip() + labs(x = NULL, y = "Open tasks")
    ggplotly(p, tooltip = "text")
  })

  output$task_status_plot <- renderPlotly({
    x <- task_data() |> count(task_status)
    ggplotly(ggplot(x, aes(task_status, n, fill = task_status)) +
      geom_col() + coord_flip() + theme(legend.position = "none") +
      labs(x = NULL, y = "Tasks"))
  })

  output$rework_plot <- renderPlotly({
    x <- task_data() |> group_by(task_name) |>
      summarise(total_rework = sum(rework_count), avg_rework = mean(rework_count),
                .groups = "drop")
    ggplotly(ggplot(x, aes(reorder(task_name, total_rework), total_rework)) +
      geom_col(fill = "#E9C46A") + coord_flip() + labs(x = NULL, y = "Rework count"))
  })

  output$overdue_plot <- renderPlotly({
    x <- task_data() |>
      filter(task_status %in% c("Not Started", "In Progress", "Blocked"),
             !is.na(due_date), due_date < raw_data()$dataset_info$as_of_date) |>
      count(priority) |>
      mutate(priority = factor(priority, levels = c("Low", "Medium", "High", "Critical")))
    ggplotly(ggplot(x, aes(priority, n, fill = priority)) +
      geom_col() + theme(legend.position = "none") + labs(x = NULL, y = "Overdue tasks"))
  })

  output$task_table <- renderDT({
    task_data() |> datatable(options = list(pageLength = 10, scrollX = TRUE), filter = "top")
  })

  # Working hours (Mon-Fri, 09:00-17:00) from Monday 2001-01-01, matching the
  # working_minutes function in the database.
  working_hours <- function(ts) {
    days <- as.integer(as.Date(ts, tz = "UTC") - as.Date("2001-01-01"))
    clock <- as.POSIXlt(ts, tz = "UTC")
    in_day <- pmin(pmax(clock$hour + clock$min / 60 - 9, 0), 8)
    (days %/% 7 * 5 + pmin(days %% 7, 5)) * 8 + ifelse(days %% 7 < 5, in_day, 0)
  }

  # Same rule as the v_handover view: task ids are sequence_id * 10 + step, so
  # task_id - 1 is the previous step. Computed here so the app needs no views.
  handovers <- reactive({
    tasks <- filtered_tasks()
    previous <- tasks |>
      filter(!is.na(completed_at)) |>
      transmute(sequence_id, task_id = task_id + 1, from_task = task_name,
                handed_over_at = completed_at)
    tasks |>
      filter(!is.na(started_at)) |>
      inner_join(previous, by = c("sequence_id", "task_id")) |>
      mutate(
        step_order = task_id %% 10,
        handover = paste(from_task, "to", task_name),
        wait_hours = working_hours(started_at) - working_hours(handed_over_at)
      )
  })

  handover_summary <- reactive({
    handovers() |>
      group_by(step_order, handover) |>
      summarise(handovers = n(), median_hours = median(wait_hours),
                p90_hours = unname(quantile(wait_hours, 0.9)), .groups = "drop") |>
      arrange(step_order)
  })

  no_handovers <- "No handovers match these filters."

  output$handover_kpis <- renderUI({
    x <- handovers()
    hours <- function(v) if (nrow(x)) sprintf("%.1f h", v) else "N/A"
    layout_columns(
      value_box("Handovers", scales::comma(nrow(x))),
      value_box("Median wait", hours(median(x$wait_hours))),
      value_box("90th percentile wait", hours(unname(quantile(x$wait_hours, 0.9))))
    )
  })

  output$handover_step_plot <- renderPlotly({
    x <- handover_summary()
    validate(need(nrow(x) > 0, no_handovers))
    p <- ggplot(x, aes(reorder(handover, -step_order), median_hours,
                       text = paste0(handover, "<br>Median: ", round(median_hours, 1),
                                     " h<br>Handovers: ", handovers))) +
      geom_col(fill = "#176B87") + coord_flip() + labs(x = NULL, y = "Median hours")
    ggplotly(p, tooltip = "text")
  })

  output$handover_priority_plot <- renderPlotly({
    x <- handovers()
    validate(need(nrow(x) > 0, no_handovers))
    x <- x |>
      group_by(priority) |>
      summarise(median_hours = median(wait_hours), n = n(), .groups = "drop") |>
      mutate(priority = factor(priority, levels = c("Low", "Medium", "High", "Critical")))
    p <- ggplot(x, aes(priority, median_hours,
                       text = paste0(priority, "<br>Median: ", round(median_hours, 1),
                                     " h<br>Handovers: ", n))) +
      geom_col(fill = "#2A9D8F") + labs(x = NULL, y = "Median hours")
    ggplotly(p, tooltip = "text")
  })

  output$handover_table <- renderDT({
    handover_summary() |>
      transmute(Handover = handover, Count = handovers,
                `Median hours` = round(median_hours, 1),
                `90th percentile hours` = round(p90_hours, 1)) |>
      datatable(options = list(dom = "t", ordering = FALSE, scrollX = TRUE), rownames = FALSE)
  })

  output$dataset_selector <- renderUI({
    req(data_state())
    selectInput("eda_dataset", "Table",
      choices = c(
        "Submissions" = "submissions",
        "eCTD sequences" = "ectd_sequences",
        "Validation attempts" = "validation_attempts",
        "Publishing tasks" = "publishing_tasks",
        "Workflow events" = "workflow_events",
        "Products" = "products",
        "Authorities" = "authorities",
        "Publishers" = "publishers"
      ),
      selected = "validation_attempts"
    )
  })

  eda_data <- reactive({
    req(input$eda_dataset)
    raw_data()[[input$eda_dataset]]
  })

  output$variable_selector <- renderUI({
    x <- eda_data()
    nums <- names(x)[vapply(x, is.numeric, logical(1)) & !grepl("(^id$|_id$)", names(x), ignore.case = TRUE)]
    selectInput("eda_numeric", "Numeric variable for distribution",
      choices = nums, selected = if (length(nums)) nums[1] else character(0))
  })

  output$group_selector <- renderUI({
    x <- eda_data()
    cats <- names(x)[vapply(x, function(z) is.character(z) || is.factor(z), logical(1))]
    selectInput("eda_group", "Group variable",
      choices = c("None", cats), selected = if (length(cats)) cats[1] else "None")
  })

  output$structure_text <- renderPrint({
    x <- eda_data()
    cat("Rows:", nrow(x), "| Columns:", ncol(x), "\n\n")
    str(x)
  })

  output$skim_text <- renderPrint({
    print(skimr::skim(eda_data()))
  })

  output$missing_table <- renderDT({
    x <- eda_data()
    tibble(
      variable = names(x),
      type = vapply(x, function(z) class(z)[1], character(1)),
      missing_n = vapply(x, function(z) sum(is.na(z)), integer(1)),
      missing_pct = round(vapply(x, function(z) mean(is.na(z)) * 100, numeric(1)), 2),
      distinct_n = vapply(x, dplyr::n_distinct, integer(1), na.rm = TRUE)
    ) |>
      arrange(desc(missing_pct)) |>
      datatable(options = list(pageLength = 10), rownames = FALSE)
  })

  output$numeric_dist_plot <- renderPlotly({
    x <- eda_data()
    req(input$eda_numeric, input$eda_numeric %in% names(x))
    validate(need(is.numeric(x[[input$eda_numeric]]), "Choose a numeric variable."))
    p <- ggplot(x, aes(x = .data[[input$eda_numeric]])) +
      geom_histogram(bins = 30, fill = "#176B87", colour = "white", na.rm = TRUE) +
      labs(x = input$eda_numeric, y = "Frequency")
    ggplotly(p)
  })

  output$categorical_plot <- renderPlotly({
    x <- eda_data()
    req(input$eda_group, input$eda_group != "None")
    validate(need(input$eda_group %in% names(x), "Choose a categorical variable."))
    z <- x |> filter(!is.na(.data[[input$eda_group]])) |>
      count(category = as.character(.data[[input$eda_group]]), sort = TRUE) |>
      slice_head(n = 20)
    p <- ggplot(z, aes(reorder(category, n), n,
                       text = paste(category, ":", n))) +
      geom_col(fill = "#2A9D8F") + coord_flip() +
      labs(x = input$eda_group, y = "Count")
    ggplotly(p, tooltip = "text")
  })

  output$correlation_plot <- renderPlot({
    x <- eda_data()
    numeric_data <- x |> select(where(is.numeric)) |> select(-matches("(^id$|_id$)", ignore.case = TRUE))
    validate(need(ncol(numeric_data) >= 2, "At least two numeric columns are required."))
    numeric_data <- numeric_data |> select(where(~ sum(!is.na(.x)) > 1))
    validate(need(ncol(numeric_data) >= 2, "Not enough populated numeric columns."))
    cm <- cor(numeric_data, use = "pairwise.complete.obs")
    corr <- as.data.frame(as.table(cm))
    ggplot(corr, aes(Var1, Var2, fill = Freq)) +
      geom_tile() + geom_text(aes(label = sprintf("%.2f", Freq)), size = 3) +
      scale_fill_gradient2(limits = c(-1, 1)) +
      labs(x = NULL, y = NULL, fill = "Pearson r") +
      theme(axis.text.x = element_text(angle = 45, hjust = 1))
  })

  output$outlier_table <- renderDT({
    x <- eda_data()
    nums <- names(x)[vapply(x, is.numeric, logical(1)) & !grepl("(^id$|_id$)", names(x), ignore.case = TRUE)]
    if (!length(nums)) return(datatable(data.frame(note = "No numeric variables in this table.")))
    out <- lapply(nums, function(nm) {
      z <- x[[nm]]
      z <- z[is.finite(z)]
      if (length(z) < 4) return(NULL)
      q <- stats::quantile(z, c(.25, .75), na.rm = TRUE)
      iqr <- q[2] - q[1]
      tibble(variable = nm, lower_bound = q[1] - 1.5 * iqr,
             upper_bound = q[2] + 1.5 * iqr,
             outlier_n = sum(z < q[1] - 1.5 * iqr | z > q[2] + 1.5 * iqr))
    }) |> bind_rows()
    datatable(out, options = list(pageLength = 10), rownames = FALSE)
  })

  output$group_summary <- renderDT({
    x <- eda_data()
    req(input$eda_group)
    if (input$eda_group == "None" || !input$eda_group %in% names(x)) {
      return(datatable(data.frame(note = "Select a group variable to calculate grouped summaries.")))
    }
    nums <- names(x)[vapply(x, is.numeric, logical(1))]
    if (!length(nums)) {
      return(datatable(data.frame(note = "No numeric variables available for grouped summaries.")))
    }
    x |>
      group_by(group = as.character(.data[[input$eda_group]])) |>
      summarise(across(all_of(nums),
        list(mean = ~mean(.x, na.rm = TRUE),
             median = ~median(.x, na.rm = TRUE),
             sd = ~sd(.x, na.rm = TRUE)),
        .names = "{.col}_{.fn}"),
        records = n(), .groups = "drop") |>
      datatable(options = list(pageLength = 10, scrollX = TRUE), rownames = FALSE)
  })

  output$duplicate_text <- renderPrint({
    x <- eda_data()
    cat("Exact duplicate rows:", sum(duplicated(x)), "\n")
    cat("Rows with any missing value:", sum(!complete.cases(x)), "\n")
    cat("Complete rows:", sum(complete.cases(x)), "\n")
    cat("\nNote: duplicate detection is exact-row based. Business-key duplicates require a domain-specific key check.\n")
  })
}

shinyApp(ui, server)
