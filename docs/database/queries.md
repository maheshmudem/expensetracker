# Queries

Two kinds of queries exist:

- **Named queries** in `lib/core/database/schema.drift`. Drift generates a typed method on `AppDatabase` for each (parameters are named, see `build.yaml`). They are used for aggregates.
- **Repository queries** built with the Drift Dart API inside `lib/features/*/data/`. They are used for simple reads, filtered lists and all writes.

Only code in `features/*/data` calls either kind. Screens use the providers listed here.

## Date boundary rules

All period maths runs on the `local_date` text column (`YYYY-MM-DD`). Strings in this format sort in date order, so plain string comparison is correct.

| Rule | Form | Used by |
|---|---|---|
| A month or a run of months is a **half-open range** | `local_date >= :fromDate AND local_date < :toDateExclusive` | `weeklySpend`, `monthlyCashflow`, `categoryBudgetStatus`, `totalByType` |
| The bounds of a month come from `YearMonth` | `startDate` = `YYYY-MM-01`, `endDateExclusive` = first day of the next month | `lib/core/time/local_date.dart` |
| "Before a date" | `local_date < :date` | `balanceBefore` |
| A run of days ending today is **closed** on both ends | `local_date >= :fromDate AND local_date <= :toDate` | `dailyMovements` |
| User-chosen filter dates are **inclusive** on both ends | `local_date >= from AND local_date <= to` | `TransactionRepository.watch` |

Half-open ranges avoid every "last day of the month" calculation: February, leap years and 31-day months need no special case.

Every query on `transactions` filters `deleted_at IS NULL`, except the two usage counts.

## Named queries

### `dailyTotals` (v2)

| | |
|---|---|
| Returns | One row per day with income or expenses: `day`, `expense_minor`, `income_minor`, ordered by day |
| Parameters | `fromDate`, `toDateExclusive` (half-open) |
| Used by | `DriftReportsRepository.watchDailyTotals(month)` → `dailyTotalsProvider` → calendar heat map |

### `categorySpendBetween` (v2)

| | |
|---|---|
| Returns | Expense totals grouped by category in a half-open range |
| Parameters | `fromDate`, `toDateExclusive` |
| Used by | `insightsProvider` to compare this month-to-date against the same days last month |

### `goalsWithSaved` (v2)

| | |
|---|---|
| Returns | Every goal plus `saved_minor` = sum of its `goal_contributions` |
| Parameters | none |
| Used by | `DriftGoalRepository.watchGoals` → `goalsProvider`, `goalsSummaryProvider` |

### `topCategories` (v2)

| | |
|---|---|
| Returns | Up to `:maxRows` active categories of `:kind`, most used since `:since` first |
| Parameters | `kind`, `since` (`YYYY-MM-DD`), `maxRows` |
| Used by | `topCategoriesProvider` → Quick Add chips |

### `tagsForTransactions` and `attachmentCounts` (v2)

| | |
|---|---|
| Returns | Tags and receipt photo counts for a page of transaction ids in one query each |
| Parameters | `ids` |
| Used by | `DriftTransactionRepository.watch` and `getById` |

### `accountBalances`

| | |
|---|---|
| Returns | Every column of each account plus `balance_minor` = sum of its rows in `account_movements` (0 when none), ordered by `sort_order`, `name` |
| Parameters | none |
| Used by | `DriftAccountRepository.watchAccounts` → `accountsProvider` (archived filtered out in Dart), `allAccountsProvider` → account pickers on the Add screen and the history filter, account management |

### `balanceBefore`

| | |
|---|---|
| Returns | One integer: total of all movements with `local_date < :date` (0 when none) |
| Parameters | `date` (`YYYY-MM-DD`) |
| Used by | `DriftReportsRepository.watchBalanceTrend` as the starting balance → `balanceTrendProvider` → Home |

### `dailyMovements`

| | |
|---|---|
| Returns | One row per day that has movements: `day`, `delta_minor` (net change that day), ordered by day |
| Parameters | `fromDate`, `toDate`, both inclusive |
| Used by | `watchBalanceTrend`, which fills the days without movements and accumulates a running balance → `balanceTrendProvider` → Home header and chart |

`watchBalanceTrend(today, days: 14)` covers the 14 days ending today: `fromDate = today - 13 days`, `toDate = today`.

### `assetsByType`

| | |
|---|---|
| Returns | One row per account type that has accounts: `type`, `balance_minor` |
| Parameters | none |
| Used by | `watchAssets` → `assetsProvider` → Reports, total assets |

Archived accounts are included, so the total equals the current balance of the balance trend.

### `weeklySpend`

| | |
|---|---|
| Returns | One row per month and week bucket with expenses: `ym` (`YYYY-MM`), `week_no` (1 to 4), `spent_minor` |
| Parameters | `fromDate`, `toDateExclusive` (half-open) |
| Used by | `watchWeeklySpend(month)` → `weeklySpendProvider(YearMonth)` → Reports, spending against the previous month |

Buckets: week 1 = days 1 to 7, week 2 = 8 to 14, week 3 = 15 to 21, week 4 = day 22 to the end of the month. The repository asks for two months at once (`previous.startDate` up to `month.endDateExclusive`) and splits the rows by `ym`.

### `monthlyCashflow`

| | |
|---|---|
| Returns | One row per month with income or expenses: `ym`, `income_minor`, `expense_minor`, ordered by month |
| Parameters | `fromDate`, `toDateExclusive` (half-open) |
| Used by | `watchCashflow(month, months: 6)` → `cashflowProvider(YearMonth)` → Reports, money overview |

Transfers are excluded. The repository returns exactly six entries ending with the selected month and fills months without rows with zeros.

### `categoryBudgetStatus`

| | |
|---|---|
| Returns | For every expense category: all category columns, `spent_minor` (expenses in the range) and `limit_minor` (the budget in force for `:ym`, or `NULL`), ordered by `sort_order`, `name` |
| Parameters | `ym` (`YYYY-MM`), `fromDate`, `toDateExclusive` (half-open, the same month) |
| Used by | `DriftBudgetRepository.watchStatus(month)` → `budgetStatusProvider(YearMonth)` → Home, Budget, Reports and Profile |

The limit is found by the correlated subquery `effective_from <= :ym ORDER BY effective_from DESC LIMIT 1`. Archived categories appear only in months where they have spending. One provider feeds all four screens so that they always show the same numbers.

### `totalByType`

| | |
|---|---|
| Returns | One integer: sum of `amount_minor` of one transaction type in the range (0 when none) |
| Parameters | `type` (`'expense'`, `'income'` or `'transfer'`), `fromDate`, `toDateExclusive` (half-open) |
| Used by | `watchProfileStats(today)` for this month's expenses and income → `profileStatsProvider` → Profile |

### `transactionCount`

| | |
|---|---|
| Returns | Number of live (not soft-deleted) transactions |
| Parameters | none |
| Used by | `watchProfileStats` (watched: a change in the count re-computes the stats) and `DriftSettingsRepository.setCurrency` (blocks a change of decimal digits once transactions exist) |

### `categoryUsage`

| | |
|---|---|
| Returns | Number of transactions that reference a category, soft-deleted ones included |
| Parameters | `categoryId` |
| Used by | Nothing at the moment. Categories are archived, not deleted, so no delete guard calls it |

### `accountUsage`

| | |
|---|---|
| Returns | Number of transactions that reference an account as source or as transfer target, soft-deleted ones included |
| Parameters | `accountId` |
| Used by | `DriftAccountRepository.delete`: an account with any transaction cannot be deleted, only archived |

Soft-deleted rows are counted on purpose: they still hold the foreign key until they are purged.

## Repository queries

### Transactions: `DriftTransactionRepository`

| Method | What it does | Used by |
|---|---|---|
| `watch({filter, limit = 50})` | Live transactions joined with their account, transfer account and category, ordered `local_date DESC, occurred_at DESC, id DESC`, limited to `limit` rows | `recentTransactionsProvider` (limit 6, Home), `transactionListProvider` (history), `BackupController.exportCsv` (everything) |
| `getById(id)` | One live transaction with the same joins, or `null` | `transactionByIdProvider(id)` → edit form |
| `create(draft)` | Validates, inserts with a new UUIDv7; `local_date` is derived from `draft.occurredAt` | Add screen |
| `update(id, draft)` | Validates, overwrites a live row; `NotFoundFailure` if none | Edit form |
| `delete(id)` | Sets `deleted_at` (soft delete) | History swipe, edit form |
| `restore(id)` | Clears `deleted_at` | Undo |
| `purgeDeleted(olderThan)` | Hard-deletes rows with `deleted_at <= now - olderThan` | `appStartupProvider`, with 30 days |

Filter rules of `watch`:

| Filter field | Condition |
|---|---|
| `type` | `type = ?` |
| `categoryId` | `category_id = ?` |
| `accountId` | `account_id = ? OR transfer_account_id = ?` (either side of a transfer) |
| `fromDate`, `toDate` | `local_date >= from`, `local_date <= to`, both inclusive |
| `query` | `LIKE '%text%'` on `merchant`, `note` or the category name. `%`, `_` and `\` in the text are escaped, so they are searched literally |

Paging is "load more": `transactionPageSizeProvider` starts at 50 and grows by 50; it resets when the filter changes. The list has more rows when its length equals the page size.

### Accounts: `DriftAccountRepository`

| Method | What it does |
|---|---|
| `watchAccounts({includeArchived})` | Runs `accountBalances`; drops archived accounts unless asked |
| `create` | Inserts at `MAX(sort_order) + 1` with today as `opening_date` |
| `update` | Changes name, type and opening balance (which changes the balance) |
| `setDefault(id)` | In one transaction: clears the flag everywhere, sets it on a non-archived account |
| `setArchived(id, archived:)` | Sets or clears `archived_at`; refuses to archive the default account |
| `delete(id)` | Refuses the default account and any account with transactions (`accountUsage`) |

### Categories: `DriftCategoryRepository`

| Method | What it does | Used by |
|---|---|---|
| `watchCategories(kind, {includeArchived})` | Categories of one kind ordered by `sort_order`, `name` | `categoriesProvider(kind)` (pickers), `allCategoriesProvider(kind)` (management) |
| `create` | Inserts at `MAX(sort_order) + 1` | Category management |
| `update` | Changes name, icon and colour; clears `short_name`. Applies to past transactions too, because they reference the category by id | Category management |
| `setArchived` | Sets or clears `archived_at`; refuses system categories | Category management |

### Budgets: `DriftBudgetRepository`

| Method | What it does |
|---|---|
| `watchStatus(month)` | Runs `categoryBudgetStatus` with the month's key and half-open bounds |
| `setLimit(categoryId, month, limitMinor)` | Upsert on `(category_id, effective_from)`: inserts a row for the month or overwrites that month's row |

### Settings: `DriftSettingsRepository`

| Method | What it does |
|---|---|
| `watch()` / `get()` | The single `app_settings` row → `settingsProvider`, `moneyFormatterProvider` |
| `setOnboardingSeen`, `setNotificationsEnabled`, `setBiometricEnabled` | Update one column and `updated_at` |
| `setCurrency` | Updates `currency_code`; refuses a currency with a different number of decimals when `transactionCount > 0` |

### Auth: `DriftAuthRepository`

| Method | Tables | Notes |
|---|---|---|
| `watchUser()` | `user_account` | → `userProvider` |
| `currentStatus()` | `user_account`, `auth_session` | No row → `noAccount`; otherwise by `is_signed_in` |
| `register` | both | Insert of the account and the session update run in one transaction |
| `signIn`, `verifyPassword`, `changePassword` | `user_account` (`failed_attempts`, `lockout_until`, `password_hash`), `auth_session` | See [../flows/startup-and-auth.md](../flows/startup-and-auth.md) |
| `signOut` | `auth_session` | |
| `updateProfile` | `user_account` | |

### Raw SQL outside `schema.drift`

| Where | Statement | Why |
|---|---|---|
| `DatabaseOpener.open` | `SELECT 1` | Forces the file to open, decrypt and migrate immediately |
| `applyKey` | `PRAGMA cipher`, `PRAGMA key`, `SELECT count(*) FROM sqlite_master`, `PRAGMA foreign_keys`, `PRAGMA journal_mode` | Key setup and verification, see [../security/security.md](../security/security.md) |
| Account and category `create` | `SELECT COALESCE(MAX(sort_order), -1) ...` | Next sort position |
| `BackupService` | `VACUUM INTO ?`, `PRAGMA rekey`, `PRAGMA integrity_check`, `SELECT id FROM app_meta LIMIT 1` | See [../flows/backup-and-recovery.md](../flows/backup-and-recovery.md) |
