# Transaction and budget flows

How a transaction is created, changed and deleted, how the change reaches every screen, and how budgets answer "what was the limit in month M".

Code: `lib/features/transactions/**`, `lib/features/budgets/**`, `lib/features/reports/**`.
Queries: [../database/queries.md](../database/queries.md).

The screens are still being connected to this layer. This document describes the data layer, which is finished and tested, and the screen behaviour at the level of the router and of the temporary wiring brief (`docs/agent-brief-screens.md`).

## The three transaction types

| Type | `account_id` | `transfer_account_id` | `category_id` | Effect on balances |
|---|---|---|---|---|
| `expense` | account the money leaves | null | an expense category | account minus amount |
| `income` | account the money enters | null | an income category | account plus amount |
| `transfer` | source account | destination account | null | source minus amount, destination plus amount; total unchanged |

`amount_minor` is always positive. Transfers are not income and not an expense: they are excluded from cashflow, weekly spending and budgets.

## Add a transaction

```mermaid
sequenceDiagram
    actor U as User
    participant UI as Add screen
    participant P as MoneyParser
    participant REPO as DriftTransactionRepository
    participant DB as Database

    U->>UI: type, amount, category or accounts, merchant, note, date
    UI->>P: tryParse amount text
    P-->>UI: integer minor units or null
    UI->>REPO: create TransactionDraft
    REPO->>REPO: draft.validate with the current time
    alt draft invalid
        REPO-->>UI: Err ValidationFailure with a field name
    else valid
        REPO->>DB: INSERT with new UUIDv7, local_date derived from occurredAt
        alt constraint or trigger rejects the row
            DB-->>REPO: SqliteException
            REPO-->>UI: Err ValidationFailure or ConflictFailure
        else stored
            REPO-->>UI: Ok with the new id
        end
    end
    UI->>U: success feedback, or failure.message in a SnackBar
```

Validation happens twice on purpose.

`TransactionDraft.validate` (domain, no database):

| Rule | Field in the failure |
|---|---|
| Amount greater than zero | `amount` |
| Transfer: a destination account, different from the source | `account` |
| Expense or income: a category | `category` |
| Merchant at most 80 characters | `merchant` |
| Note at most 500 characters | `note` |
| Date not after the end of today (later today is allowed) | `date` |

The database then enforces the same shape with `CHECK` constraints, foreign keys and the category-kind trigger ([../database/schema.md](../database/schema.md)). A bug in the Dart code cannot store an invalid row.

The repository also normalises: merchant and note are trimmed and stored as `NULL` when empty; a transfer never keeps a category; an expense or income never keeps a transfer account.

Amount input goes through `MoneyParser.tryParse(text, decimalDigits: currency.decimalDigits)`. It never uses a `double`, rejects more decimals than the currency has, and rejects amounts above 999,999,999.99 (for two-decimal currencies).

## Edit

The edit form is the Add screen opened at `/transactions/edit/:id` (`AppRoutes.editTransaction(id)`).

1. `transactionByIdProvider(id)` loads the entry once. It returns `null` when the transaction is gone or soft-deleted.
2. Saving calls `TransactionRepository.update(id, draft)`, with the same validation as `create`.
3. `update` only touches live rows. If nothing was updated the result is `NotFoundFailure`.

`local_date` is recalculated from the new `occurredAt`, so moving a transaction to another day moves it between months in every report. Changing the type is allowed, for example from an expense to a transfer.

## Delete and undo

```mermaid
sequenceDiagram
    actor U as User
    participant UI as History or edit form
    participant REPO as TransactionRepository
    participant DB as Database

    U->>UI: swipe the row or tap delete
    UI->>REPO: delete id
    REPO->>DB: set deleted_at to now
    DB-->>UI: streams emit, the row disappears everywhere
    UI->>U: SnackBar with Undo
    opt user taps Undo
        UI->>REPO: restore id
        REPO->>DB: set deleted_at to null
        DB-->>UI: streams emit, the row is back
    end
    Note over DB: at a later app start, rows deleted over 30 days ago are removed for good
```

Deletion is soft: the row stays in the table with `deleted_at` set, and every query and index ignores it. The purge runs in `appStartupProvider` (`purgeDeleted(const Duration(days: 30))`). There is no screen that lists deleted transactions; Undo is only offered in the SnackBar.

A soft-deleted transaction still references its account and category until it is purged. That is why an account with recently deleted transactions cannot be deleted yet.

## Transfers

A transfer is one row with two accounts. The `account_movements` view turns it into two movements, `-amount` on the source and `+amount` on the destination.

- The Home screen's transfer button sets `addExpensePresetProvider` to `TransactionType.transfer` and switches to the Add tab; the Add screen applies the preset and clears it.
- In the history, the account filter matches a transfer on either side.
- The default title of a transfer row is `Source → Destination` (`TransactionEntry.title`).

## How a saved transaction reaches every screen

No screen is told to refresh. Each provider watches a Drift query; Drift re-runs the query when a table it reads changes.

```mermaid
flowchart TD
    W["create, update, delete or restore"] --> T[("transactions table")]
    T --> Q1["watch with limit 6"]
    T --> Q2["watch with filter and page size"]
    T --> Q3["dailyMovements and balanceBefore"]
    T --> Q4["categoryBudgetStatus"]
    T --> Q5["weeklySpend"]
    T --> Q6["monthlyCashflow"]
    T --> Q7["assetsByType"]
    T --> Q8["accountBalances"]
    T --> Q9["transactionCount and totalByType"]

    Q1 --> P1["recentTransactionsProvider"] --> HOME["Home"]
    Q3 --> P3["balanceTrendProvider"] --> HOME
    Q4 --> P4["budgetStatusProvider"] --> HOME
    P4 --> BUDGET["Budget"]
    P4 --> REPORTS["Reports"]
    P4 --> PROFILE["Profile"]
    Q5 --> P5["weeklySpendProvider"] --> REPORTS
    Q6 --> P6["cashflowProvider"] --> REPORTS
    Q7 --> P7["assetsProvider"] --> REPORTS
    Q9 --> P9["profileStatsProvider"] --> PROFILE
    Q2 --> P2["transactionListProvider"] --> HISTORY["History"]
    Q8 --> P8["accountsProvider"] --> PICKERS["Account pickers"]
```

Consequences:

- Home, Budget, Reports and Profile always agree on spending per category, because all four read `budgetStatusProvider`.
- The total on Home (`BalanceTrend.currentMinor`) equals the sum in Reports (`AssetTotals.totalMinor`); a test asserts it.
- "Today" comes from `todayProvider`. `lib/app.dart` refreshes it when the app resumes, so the 14-day trend and the current month move forward after midnight without a restart.

## Budgets

### Status of one category in one month

`budgetStatusProvider(month)` returns a `CategoryBudgetStatus` for every expense category: `spentMinor`, `limitMinor` and the derived values.

| State | Rule (integers only) |
|---|---|
| `noBudget` | no limit, or limit 0 |
| `over` | `spent > limit` |
| `nearLimit` | `spent * 100 >= limit * 80` and not over |
| `onTrack` | everything else |

The 80% threshold is one constant, `CategoryBudgetStatus.nearLimitPercent`. `BudgetSummary` adds the items up (total limit, total spent, counts) and computes a `score`: the share of the total limit that was not overspent, 0 to 100, or `null` when no budget is set.

### Setting a limit

```mermaid
sequenceDiagram
    actor U as User
    participant UI as Edit limit sheet
    participant REPO as DriftBudgetRepository
    participant DB as budgets table

    U->>UI: new limit for a category
    UI->>REPO: setLimit category, current month, limit in minor units
    alt limit negative
        REPO-->>UI: Err ValidationFailure
    else
        REPO->>DB: upsert on category_id and effective_from
        DB-->>UI: budgetStatusProvider emits the new status
    end
```

The Budget screen always passes the current month (`currentMonthProvider`). Setting a limit twice in the same month overwrites that month's row. A limit of 0 removes the budget from that month on.

### Effective dating

A budget row means "from this month on, the limit is X". The limit for month M is the row with the greatest `effective_from` that is not after M:

```sql
SELECT b.limit_minor FROM budgets b
 WHERE b.category_id = c.id AND b.effective_from <= :ym
 ORDER BY b.effective_from DESC LIMIT 1
```

Example for one category:

| Rows in `budgets` | `effective_from` | `limit_minor` |
|---|---|---|
| 1 | `2026-05` | 30000 |
| 2 | `2026-07` | 40000 |
| 3 | `2026-09` | 0 |

| Month asked | Row that applies | Result |
|---|---|---|
| 2026-04 | none | no budget |
| 2026-05 | row 1 | 300.00 |
| 2026-06 | row 1 | 300.00 |
| 2026-07 | row 2 | 400.00 |
| 2026-08 | row 2 | 400.00 |
| 2026-09 and later | row 3 | no budget (limit 0) |

Raising the limit in July did not change what May and June report. That is the point of the design; see [ADR 0006](../adr/0006-effective-dated-budgets.md).

Reports shows the status of the month selected in `selectedReportMonthProvider`, so looking at an earlier month shows the limit that was in force then.

## Tests

| File | Covers |
|---|---|
| `test/features/transaction_repository_test.dart` | create, validation, update, soft delete, restore, purge, ordering, filters, search, stream re-emission |
| `test/features/budget_and_reports_test.dart` | budget states and summary, effective dating, archived categories, balance trend, weekly buckets, cashflow, assets, profile stats |
| `test/core/database/schema_test.dart` | constraints, trigger, view signs |
| `test/presentation/*_screen_test.dart` | the wired screens end to end against an in-memory database |
