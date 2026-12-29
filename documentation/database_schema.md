# Database schema overview

Schema: `regops`

## Relationship overview

```mermaid
erDiagram
    PRODUCTS ||--o{ SUBMISSIONS : "product_id"
    AUTHORITIES ||--o{ SUBMISSIONS : "authority_id"
    PUBLISHERS ||--o{ SUBMISSIONS : "lead_publisher_id"
    SUBMISSIONS ||--o{ ECTD_SEQUENCES : "submission_id"
    ECTD_SEQUENCES ||--o{ VALIDATION_ATTEMPTS : "sequence_id"
    ECTD_SEQUENCES ||--o{ PUBLISHING_TASKS : "sequence_id"
    VALIDATION_ATTEMPTS ||--o{ VALIDATION_ERRORS : "validation_id"
    VALIDATION_ERROR_CODES ||--o{ VALIDATION_ERRORS : "error_code"
    SUBMISSIONS ||--o{ WORKFLOW_EVENTS : "submission_id"
    ECTD_SEQUENCES ||--o{ WORKFLOW_EVENTS : "sequence_id"
    PUBLISHERS ||--o{ PUBLISHING_TASKS : "assigned_to"
```

## Table grain

| Table | One row represents |
|---|---|
| products | One fictional medicinal product |
| authorities | One authority reference entry |
| publishers | One fictional team member |
| submissions | One submission request/project |
| ectd_sequences | One sequence within a submission |
| validation_attempts | One validation attempt for a sequence |
| validation_errors | One error found by a validation attempt |
| validation_error_codes | One invented error type |
| publishing_tasks | One task associated with a sequence |
| workflow_events | One recorded workflow milestone |
| dataset_info | The single reporting date of the dataset |

## Key relationships

- `submissions.product_id` → `products.product_id`
- `submissions.authority_id` → `authorities.authority_id`
- `submissions.lead_publisher_id` → `publishers.publisher_id`
- `ectd_sequences.submission_id` → `submissions.submission_id`
- `validation_attempts.sequence_id` → `ectd_sequences.sequence_id`
- `publishing_tasks.sequence_id` → `ectd_sequences.sequence_id`
- `publishing_tasks.assigned_to` → `publishers.publisher_id`
- `workflow_events.submission_id` → `submissions.submission_id`
- `workflow_events.sequence_id` → `ectd_sequences.sequence_id`

## Analytical grain warning

Do not directly count submissions after joining to both sequences and validation attempts: one submission can expand into multiple rows. Use distinct submission IDs or aggregate each child table before joining to avoid inflated counts.
