# Data dictionary

All records are synthetic training data.

## Reference tables

### `products`
- `product_id`: Primary key.
- `product_code`: Unique fictional product code.
- `product_name`: Fictional product name.
- `therapeutic_area`: Therapeutic category.
- `product_type`: Broad product classification.

### `authorities`
- `authority_id`: Primary key.
- `authority_code`: Short authority code.
- `authority_name`: Authority display name.
- `region`: Broad geographic region.

### `publishers`
- `publisher_id`: Primary key.
- `publisher_name`: Fictional team member label.
- `team`: Publishing team.
- `experience_years`: Synthetic years of experience.

### `dataset_info`
- `as_of_date`: Fixed reporting date of the synthetic data. Used for overdue and ageing measures.

## Operational tables

### `submissions`
- `submission_id`: Primary key.
- `submission_ref`: Unique fictional internal reference.
- `product_id`, `authority_id`, `lead_publisher_id`: Foreign keys.
- `submission_type`: Illustrative submission category.
- `application_number`: Fictional application reference.
- `eSubmission_format`: eCTD or NeeS in generated sample.
- `current_status`: Simplified operational status.
- `received_date`, `target_date`, `submitted_date`: Key dates.

### `ectd_sequences`
- `sequence_id`: Primary key.
- `submission_id`: Parent submission foreign key.
- `sequence_number`: Sequence number, unique within a submission.
- `sequence_type`: Illustrative sequence category.
- `lifecycle_operation`: Simplified lifecycle operation label.
- `sequence_status`: Operational sequence state.
- `planned_date`, `published_date`, `transmitted_date`, `acknowledgement_date`: Milestone dates.
- `publishing_tool`: Synthetic tool label.

### `validation_attempts`
- `validation_id`: Primary key.
- `sequence_id`: Sequence foreign key.
- `attempt_number`: Attempt order within a sequence.
- `validation_date`: Timestamp of validation.
- `validation_tool`: Synthetic validator name.
- `validation_profile`: Illustrative validation profile.
- `validation_result`: Passed, Failed or Passed with Warnings.
- `error_count`, `warning_count`: Synthetic issue counts.

### `validation_errors`
- `error_id`: Primary key.
- `validation_id`: Validation attempt foreign key.
- `error_code`: Error type foreign key.

### `validation_error_codes`
- `error_code`: Invented code, not an authority criterion.
- `category`, `description`: What the error means.

### `publishing_tasks`
- `task_id`: Primary key.
- `sequence_id`: Sequence foreign key.
- `assigned_to`: Publisher foreign key.
- `task_name`: Work type, such as document QC or XML backbone.
- `task_status`: Not Started, In Progress, Blocked, Completed or Cancelled.
- `priority`: Low, Medium, High or Critical.
- `start_date`, `due_date`, `completion_date`: Task dates.
- `started_at`, `completed_at`: Task timestamps, on the same days as `start_date` and `completion_date`. A task starts only after the previous one in its sequence is completed.
- `rework_count`: Synthetic rework count.

### `workflow_events`
- `event_id`: Primary key.
- `submission_id`: Parent submission foreign key.
- `sequence_id`: Optional sequence foreign key.
- `event_type`: Milestone label.
- `event_date`: Event timestamp.
- `event_status`: Associated status label.
- `event_notes`: Short event description.
