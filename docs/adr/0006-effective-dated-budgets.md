# 0006. Effective-dated budgets

- Status: Accepted
- Date: 2026-11-29

## Context

A budget is a monthly spending limit for an expense category. Limits change over time. Two simple designs both have a flaw:

- **One limit per category.** Raising the limit today changes how every past month is judged: a month that was over budget suddenly looks fine.
- **One row per category and month.** Every new month needs rows to be created by some job, or months without a row have no budget.

## Decision

- Store a budget as "from this month on": `budgets(category_id, effective_from 'YYYY-MM', limit_minor)`, unique on `(category_id, effective_from)`.
- The limit for month M is the row with the greatest `effective_from <= M` (a correlated subquery in `categoryBudgetStatus`).
- `setLimit(category, month, limit)` is an upsert on that unique pair: it inserts a row for the month or overwrites that month's row.
- A limit of `0` means "no budget from this month on". No row at or before M also means no budget.

## Consequences

- Past months keep the limit that was in force then. Reports for earlier months stay stable.
- A limit carries forward automatically. Nothing has to run at the start of a month.
- Setting the limit several times in one month keeps a single row.
- The history of limits is kept implicitly (one row per change month).
- The lookup is slightly more complex than a join; it is written once, in SQL.
- The Budget screen always edits the current month. Changing a past month's limit after the fact is possible through the repository but has no UI.
- Rows are never deleted; removing a budget is a `0` row.
