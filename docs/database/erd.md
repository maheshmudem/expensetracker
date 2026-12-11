# Entity relationship diagram

All fifteen tables of schema version 2. Column details are in [schema.md](schema.md).

```mermaid
erDiagram
    accounts ||--o{ transactions : "account_id"
    accounts |o--o{ transactions : "transfer_account_id"
    categories |o--o{ transactions : "category_id"
    categories ||--o{ budgets : "category_id"
    recurring_rules |o--o{ transactions : "recurring_id"
    accounts ||--o{ recurring_rules : "account_id"
    categories |o--o{ recurring_rules : "category_id"
    goals ||--o{ goal_contributions : "goal_id"
    transactions ||--o{ transaction_tags : "transaction_id"
    tags ||--o{ transaction_tags : "tag_id"
    transactions ||--o{ attachments : "transaction_id"
    accounts |o--o{ templates : "account_id"
    categories |o--o{ templates : "category_id"

    accounts {
        TEXT id PK
        TEXT name UK
        TEXT type
        INTEGER opening_balance_minor
        TEXT opening_date
        INTEGER sort_order
        BOOLEAN is_default
        INTEGER archived_at
        INTEGER created_at
        INTEGER updated_at
    }

    categories {
        TEXT id PK
        TEXT kind
        TEXT name
        TEXT short_name
        TEXT icon_key
        INTEGER color_argb
        INTEGER sort_order
        BOOLEAN is_system
        INTEGER archived_at
        INTEGER created_at
        INTEGER updated_at
    }

    transactions {
        TEXT id PK
        TEXT type
        INTEGER amount_minor
        TEXT account_id FK
        TEXT transfer_account_id FK
        TEXT category_id FK
        TEXT merchant
        TEXT note
        TEXT local_date
        INTEGER occurred_at
        INTEGER created_at
        INTEGER updated_at
        INTEGER deleted_at
        TEXT recurring_id FK
    }

    recurring_rules {
        TEXT id PK
        TEXT type
        INTEGER amount_minor
        TEXT account_id FK
        TEXT transfer_account_id FK
        TEXT category_id FK
        TEXT frequency
        INTEGER interval_count
        INTEGER anchor_day
        TEXT start_date
        TEXT next_date
        TEXT end_date
        INTEGER remind_days_before
        INTEGER paused_at
    }

    goals {
        TEXT id PK
        TEXT name
        INTEGER target_minor
        TEXT target_date
        TEXT icon_key
        INTEGER color_argb
        INTEGER completed_at
        INTEGER archived_at
    }

    goal_contributions {
        TEXT id PK
        TEXT goal_id FK
        INTEGER amount_minor
        TEXT local_date
        TEXT note
    }

    tags {
        TEXT id PK
        TEXT name UK
        INTEGER color_argb
    }

    transaction_tags {
        TEXT transaction_id PK
        TEXT tag_id PK
    }

    attachments {
        TEXT id PK
        TEXT transaction_id FK
        TEXT mime_type
        BLOB bytes
    }

    templates {
        TEXT id PK
        TEXT name
        TEXT type
        INTEGER amount_minor
        TEXT account_id FK
        TEXT category_id FK
        INTEGER sort_order
        INTEGER use_count
    }

    budgets {
        TEXT id PK
        TEXT category_id FK
        TEXT effective_from
        INTEGER limit_minor
        INTEGER created_at
        INTEGER updated_at
    }

    app_meta {
        INTEGER id PK
        TEXT install_id
        INTEGER created_at
        INTEGER created_schema_version
        INTEGER last_backup_at
        INTEGER last_restore_at
    }

    app_settings {
        INTEGER id PK
        TEXT currency_code
        BOOLEAN onboarding_seen
        BOOLEAN notifications_enabled
        BOOLEAN biometric_enabled
        INTEGER auto_lock_seconds
        INTEGER updated_at
        TEXT theme_mode
        BOOLEAN hide_amounts
        BOOLEAN app_lock_enabled
        BOOLEAN budget_alerts_enabled
        INTEGER backup_reminder_days
        BOOLEAN quick_ball_enabled
        TEXT quick_ball_side
        INTEGER quick_ball_y_permille
    }

    user_account {
        INTEGER id PK
        TEXT display_name
        TEXT email
        TEXT password_hash
        INTEGER password_changed_at
        INTEGER failed_attempts
        INTEGER lockout_until
        INTEGER created_at
        INTEGER updated_at
        TEXT pin_hash
    }

    auth_session {
        INTEGER id PK
        BOOLEAN is_signed_in
        INTEGER signed_in_at
    }
```

## Legend

| Notation | Meaning |
|---|---|
| `PK` | Primary key |
| `FK` | Foreign key. Money references use `ON DELETE RESTRICT`; v2 child tables use `CASCADE`; `transactions.recurring_id` uses `SET NULL` |
| `UK` | Unique |
| Double bar then circle and crow's foot | Exactly one parent, zero or more children |
| Circle and bar then circle and crow's foot | Zero or one parent (the column is nullable), zero or more children |

## Notes

- `transactions.account_id` is always set. `transfer_account_id` is set only for transfers and must differ from `account_id`. `category_id` is set for expenses and income and is `NULL` for transfers.
- A trigger checks that the category's `kind` equals the transaction's `type`.
- `categories` is unique on `(kind, name)`; `budgets` is unique on `(category_id, effective_from)`. Budgets are meant for expense categories; the schema itself does not restrict the kind.
- `app_meta`, `app_settings`, `auth_session` and `user_account` have no relationships. Each holds at most one row (`id = 1`). They are in the same database because the database belongs to one user.
- The view `account_movements` is derived from `transactions` and `accounts` and is not shown; see [schema.md](schema.md#view-account_movements).
