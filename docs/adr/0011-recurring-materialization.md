# 0011. Recurring transactions are materialized on open

- Status: Accepted
- Date: 2026-12-06

## Context

Users want rent, salaries and subscriptions entered automatically. The app has no server and no background job runner, and Android/iOS give no guarantee that a background task runs on a given day. Balances, budgets and reports are all derived from `transactions` ([0005](0005-derived-account-balances.md)), so a recurring item only counts once it is a real transaction row.

## Decision

- A `recurring_rules` row describes the template (type, amount, accounts, category, frequency, interval, `anchor_day`, `start_date`, `end_date`, `remind_days_before`, `paused_at`) and `next_date`, the first date not yet created.
- `RecurringRepository.materializeDue(today)` inserts one transaction per due date up to and including today, in one database transaction, then moves `next_date` forward. It runs at startup and when the app resumes on a new day.
- Generated transactions carry `recurring_id`. A unique partial index on `(recurring_id, local_date)` makes the run idempotent: running it twice never duplicates.
- Monthly and yearly rules keep `anchor_day`, clamped to the month length (31 Jan → 28/29 Feb → 31 Mar).
- A run creates at most 400 occurrences per rule, so a daily rule left for years cannot freeze the app.
- Deleting a rule keeps the transactions it created (`ON DELETE SET NULL`). Editing or deleting a generated transaction does not regenerate it.

## Consequences

- No background execution and no extra permission is needed; the data is correct whenever the user looks at it.
- A transaction due today appears the first time the app is opened today, not at midnight.
- Reminders before a due date are separate local notifications ([0013](0013-local-notifications.md)).
