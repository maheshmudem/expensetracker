# Database schema

The whole schema is defined in one file, `lib/core/database/schema.drift`: 15 tables, 10 indexes, 2 triggers, 1 view and the named queries. Drift generates the Dart code (`app_database.g.dart`) from it. Current schema version: **2** (`AppDatabase.schemaVersion`). Version 2 added recurring rules, goals, tags, attachments, templates and new settings; see [migrations.md](migrations.md).

Related: [erd.md](erd.md), [queries.md](queries.md), [migrations.md](migrations.md).

## Conventions

| Thing | Stored as | Rule |
|---|---|---|
| Money | `INTEGER` minor units (cents, paise, whole yen) | Never `REAL`. Column names end in `_minor` |
| Timestamps | `INTEGER` unix seconds, UTC | Column names end in `_at` |
| Calendar dates | `TEXT` `YYYY-MM-DD`, as the user saw them | `local_date`, `opening_date`. All period maths uses these |
| Months | `TEXT` `YYYY-MM` | `budgets.effective_from` |
| Ids | `TEXT` UUIDv7 | Seed rows use fixed readable ids such as `acc_cash` |
| Booleans | `BOOLEAN` (stored as 0 / 1) | |
| Single-row tables | `id INTEGER PRIMARY KEY CHECK (id = 1)` | A second row is impossible |
| Enumerations | `TEXT` with a `CHECK (... IN (...))` | Values equal the Dart enum names |
| Soft delete / archive | Nullable `deleted_at` / `archived_at` timestamp | `NULL` means live |

Foreign keys are enforced: `PRAGMA foreign_keys = ON` is set on every connection (`applyKey` in `database_opener.dart` and `beforeOpen` in `app_database.dart`). Foreign keys to accounts and categories from money rows are `ON DELETE RESTRICT`; child rows of v2 tables (contributions, tag links, attachments) use `CASCADE`, and `transactions.recurring_id` uses `SET NULL`.

The database holds the data of exactly one user. There is no `user_id` column anywhere (see [ADR 0003](../adr/0003-single-user-database.md)).

## Tables

### `app_meta` (single row)

Facts about this installation.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | INTEGER | no | | PK, `CHECK (id = 1)` | Forces a single row |
| `install_id` | TEXT | no | | | Random UUIDv4 created with the database |
| `created_at` | INTEGER | no | | | When the database was created |
| `created_schema_version` | INTEGER | no | | | Schema version at creation |
| `last_backup_at` | INTEGER | yes | | | Set by `BackupService.createBackup` |
| `last_restore_at` | INTEGER | yes | | | Set by `BackupService.restore` |

### `app_settings` (single row)

User preferences.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | INTEGER | no | | PK, `CHECK (id = 1)` | Forces a single row |
| `currency_code` | TEXT | no | `'USD'` | `length = 3` | Display currency of every amount |
| `onboarding_seen` | BOOLEAN | no | `FALSE` | | Onboarding completed or skipped |
| `notifications_enabled` | BOOLEAN | no | `TRUE` | | Master switch for local reminders (bills, budget alerts, backup) |
| `biometric_enabled` | BOOLEAN | no | `FALSE` | | Biometrics may unlock the app |
| `auto_lock_seconds` | INTEGER | no | `60` | `>= 0` | Seconds in the background before the app locks (0 = immediately) |
| `updated_at` | INTEGER | no | | | Last change |
| `theme_mode` | TEXT | no | `'system'` | `IN ('system', 'light', 'dark')` | v2. Theme |
| `hide_amounts` | BOOLEAN | no | `FALSE` | | v2. Privacy mode: amounts masked on screen |
| `app_lock_enabled` | BOOLEAN | no | `FALSE` | | v2. Lock on cold start and after `auto_lock_seconds` away. Migrated from `biometric_enabled` |
| `budget_alerts_enabled` | BOOLEAN | no | `TRUE` | | v2. Alert when a budget reaches 80 % / 100 % |
| `backup_reminder_days` | INTEGER | no | `30` | `>= 0` | v2. Days without a backup before a reminder; 0 = off |
| `quick_ball_enabled` | BOOLEAN | no | `TRUE` | | v2. Floating quick-add button shown |
| `quick_ball_side` | TEXT | no | `'right'` | `IN ('left', 'right')` | v2. Edge the Quick Ball rests on |
| `quick_ball_y_permille` | INTEGER | no | `700` | `0..1000` | v2. Vertical position of the Quick Ball |

### `user_account` (zero or one row)

The local account. The row is created by registration, so the table is empty until then.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | INTEGER | no | | PK, `CHECK (id = 1)` | At most one account |
| `display_name` | TEXT | no | | trimmed length 1 to 60 | Name shown in the app |
| `email` | TEXT | no | | `COLLATE NOCASE`, length 3 to 254 | Sign-in identifier; never leaves the device |
| `password_hash` | TEXT | no | | | Argon2id hash in the format described in [../security/security.md](../security/security.md) |
| `password_changed_at` | INTEGER | no | | | Last password change |
| `failed_attempts` | INTEGER | no | `0` | `>= 0` | Consecutive wrong passwords |
| `lockout_until` | INTEGER | yes | | | Sign-in is refused until this time |
| `created_at` | INTEGER | no | | | |
| `updated_at` | INTEGER | no | | | |
| `pin_hash` | TEXT | yes | | | v2. Optional unlock PIN, Argon2id like the password ([ADR 0012](../adr/0012-app-lock-pin.md)) |

### `auth_session` (single row)

Whether the user is signed in. Stored in the database so a remembered session survives a restart.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | INTEGER | no | | PK, `CHECK (id = 1)` | Forces a single row |
| `is_signed_in` | BOOLEAN | no | `FALSE` | | Session flag |
| `signed_in_at` | INTEGER | yes | | | When the session started; `NULL` when signed out |

### `accounts`

Places where money is held.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | TEXT | no | | PK | |
| `name` | TEXT | no | | `COLLATE NOCASE`, trimmed length 1 to 40, `UNIQUE` | Display name, unique ignoring case |
| `type` | TEXT | no | | `IN ('cash', 'savings', 'investment')` | Groups accounts in Reports |
| `opening_balance_minor` | INTEGER | no | `0` | | Balance before the first recorded transaction; may be negative |
| `opening_date` | TEXT | no | | `YYYY-MM-DD` pattern | Date the opening balance counts from |
| `sort_order` | INTEGER | no | `0` | | Display order |
| `is_default` | BOOLEAN | no | `FALSE` | at most one `TRUE` (index) | Account preselected for new transactions |
| `archived_at` | INTEGER | yes | | | Hidden from pickers when set; still counted in totals |
| `created_at` | INTEGER | no | | | |
| `updated_at` | INTEGER | no | | | |

There is no balance column. See [Derived balances](#view-account_movements).

### `categories`

Labels for expenses and income.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | TEXT | no | | PK | |
| `kind` | TEXT | no | | `IN ('expense', 'income')` | Which transaction type may use it |
| `name` | TEXT | no | | `COLLATE NOCASE`, trimmed length 1 to 40, `UNIQUE (kind, name)` | Full name, unique per kind |
| `short_name` | TEXT | yes | | length `<= 14` | Shorter label for tight layouts. Cleared when the user renames the category |
| `icon_key` | TEXT | no | | | Key into `CategoryIcons` (not a code point) |
| `color_argb` | INTEGER | no | | | 32-bit ARGB colour |
| `sort_order` | INTEGER | no | `0` | | Display order |
| `is_system` | BOOLEAN | no | `FALSE` | | System categories ("Other") cannot be archived |
| `archived_at` | INTEGER | yes | | | Hidden from pickers when set; kept for history |
| `created_at` | INTEGER | no | | | |
| `updated_at` | INTEGER | no | | | |

Categories are never deleted, only archived.

### `transactions`

Every expense, income and transfer.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | TEXT | no | | PK | UUIDv7 |
| `type` | TEXT | no | | `IN ('expense', 'income', 'transfer')` | Direction of the money |
| `amount_minor` | INTEGER | no | | `> 0` | Always positive; the sign comes from `type` |
| `account_id` | TEXT | no | | FK `accounts(id)` RESTRICT | Account the money leaves (expense, transfer) or enters (income) |
| `transfer_account_id` | TEXT | yes | | FK `accounts(id)` RESTRICT | Destination of a transfer |
| `category_id` | TEXT | yes | | FK `categories(id)` RESTRICT | Category; `NULL` for transfers |
| `merchant` | TEXT | yes | | length `<= 80` | Payee or source |
| `note` | TEXT | yes | | length `<= 500` | Free text |
| `local_date` | TEXT | no | | `YYYY-MM-DD` pattern | Calendar date the user chose; drives all period maths |
| `occurred_at` | INTEGER | no | | | Exact date and time, for ordering within a day and for display |
| `created_at` | INTEGER | no | | | |
| `updated_at` | INTEGER | no | | | |
| `deleted_at` | INTEGER | yes | | | Soft delete marker |
| `recurring_id` | TEXT | yes | | FK `recurring_rules(id)` SET NULL | v2. Rule that created this transaction |

Table-level `CHECK`:

- a transfer has a `transfer_account_id` different from `account_id` and no category;
- an expense or income has a category and no `transfer_account_id`.

Soft-deleted rows are ignored by every index and query except the usage counts. They are removed for good 30 days after deletion, at app startup (`purgeDeleted`).

### `budgets`

Monthly spending limits, effective-dated.

| Column | Type | Null | Default | Constraints | Purpose |
|---|---|---|---|---|---|
| `id` | TEXT | no | | PK | |
| `category_id` | TEXT | no | | FK `categories(id)` RESTRICT | The expense category |
| `effective_from` | TEXT | no | | `YYYY-MM` pattern, `UNIQUE (category_id, effective_from)` | First month this limit applies to |
| `limit_minor` | INTEGER | no | | `>= 0` | Monthly limit. `0` means "no budget from this month on" |
| `created_at` | INTEGER | no | | | |
| `updated_at` | INTEGER | no | | | |

The limit for month M is the row with the greatest `effective_from <= M`. See [../flows/transactions-and-budgets.md](../flows/transactions-and-budgets.md).

### `recurring_rules` (v2)

Templates that create a transaction on every due date ([ADR 0011](../adr/0011-recurring-materialization.md)).

| Column | Type | Null | Constraints | Purpose |
|---|---|---|---|---|
| `id` | TEXT | no | PK | |
| `type`, `amount_minor`, `account_id`, `transfer_account_id`, `category_id`, `merchant`, `note` | | | Same rules as `transactions`, including the transfer/category `CHECK` | Copied into every generated transaction |
| `frequency` | TEXT | no | `IN ('daily','weekly','monthly','yearly')` | |
| `interval_count` | INTEGER | no | `1..365` | Every N periods |
| `anchor_day` | INTEGER | no | `1..31` | Day of month kept across short months |
| `start_date`, `next_date`, `end_date` | TEXT | end nullable | `YYYY-MM-DD` | `next_date` is the first date not created yet |
| `remind_days_before` | INTEGER | yes | `0..30` | Reminder notification; `NULL` = none |
| `paused_at` | INTEGER | yes | | Paused rules create nothing |
| `created_at`, `updated_at` | INTEGER | no | | |

### `goals` and `goal_contributions` (v2)

Savings goals keep their own deposits and do not change account balances.

| Table | Key columns |
|---|---|
| `goals` | `name` (1..40, NOCASE), `target_minor > 0`, `target_date` (nullable), `icon_key`, `color_argb`, `completed_at`, `archived_at` |
| `goal_contributions` | `goal_id` FK CASCADE, `amount_minor <> 0` (negative = withdrawal), `local_date`, `note` (<= 200) |

### `tags` and `transaction_tags` (v2)

| Table | Key columns |
|---|---|
| `tags` | `name` (1..24, NOCASE, `UNIQUE`), `color_argb` |
| `transaction_tags` | PK `(transaction_id, tag_id)`, both FK CASCADE |

### `attachments` (v2)

Receipt photos inside the encrypted database ([ADR 0014](../adr/0014-attachments-in-db.md)): `transaction_id` FK CASCADE, `mime_type IN ('image/jpeg','image/png')`, `bytes BLOB` with `length 1..2097152`.

### `templates` (v2)

Favourite transactions for one-tap entry: `name` (1..30), `type`, optional `amount_minor` (`NULL` = ask), optional `account_id` / `transfer_account_id` / `category_id` (FK CASCADE), `merchant`, `note`, `sort_order`, `use_count`.

## Indexes

| Index | Definition | Why |
|---|---|---|
| `accounts_one_default` | `UNIQUE (is_default) WHERE is_default = 1` | Guarantees at most one default account |
| `tx_by_date` | `(local_date DESC, occurred_at DESC, id DESC) WHERE deleted_at IS NULL` | The history list and the recent list read in exactly this order. A test checks that the query plan uses it |
| `tx_by_category_date` | `(category_id, local_date) WHERE deleted_at IS NULL` | Spending per category in a month (budget status), category filter |
| `tx_by_account_date` | `(account_id, local_date) WHERE deleted_at IS NULL` | Account movements and the account filter |
| `tx_by_transfer_account` | `(transfer_account_id, local_date) WHERE transfer_account_id IS NOT NULL AND deleted_at IS NULL` | The receiving side of transfers |
| `tx_by_type_date` | `(type, local_date) WHERE deleted_at IS NULL` | Totals of one type in a date range (cashflow, weekly spend) |
| `tx_recurring_once` | `UNIQUE (recurring_id, local_date) WHERE recurring_id IS NOT NULL` | v2. A rule never creates the same day twice; makes materialization idempotent |
| `goal_contributions_by_goal` | `(goal_id, local_date)` | v2. Goal history |
| `transaction_tags_by_tag` | `(tag_id)` | v2. Filter by tag |
| `attachments_by_transaction` | `(transaction_id)` | v2. Photos of a transaction |

All transaction indexes are partial: soft-deleted rows cost nothing.

The `UNIQUE` constraints on `accounts(name)`, `categories(kind, name)` and `budgets(category_id, effective_from)` create implicit indexes. The last one also serves the "latest limit at or before month M" lookup.

## Triggers

| Trigger | Fires | Effect |
|---|---|---|
| `tx_category_kind_insert` | `BEFORE INSERT ON transactions` when `category_id` is not null | Aborts with `category_kind_mismatch` if the category's `kind` differs from the transaction's `type` |
| `tx_category_kind_update` | `BEFORE UPDATE OF category_id, type ON transactions` when `category_id` is not null | Same check on update |

An expense therefore always has an expense category and an income an income category. `guard` turns the abort into a `ValidationFailure` for the field `category`.

## View: `account_movements`

One signed row per money movement of an account:

| Source | `account_id` | `delta_minor` |
|---|---|---|
| Live income | `account_id` | `+amount_minor` |
| Live expense or transfer (sending side) | `account_id` | `-amount_minor` |
| Live transfer (receiving side) | `transfer_account_id` | `+amount_minor` |
| Every account | `id` | `opening_balance_minor`, dated `opening_date` |

Columns: `account_id`, `local_date`, `delta_minor`.

A balance is always `SUM(delta_minor)` over this view: per account, per account type, or over everything for the total. Because a transfer contributes `-x` and `+x`, it never changes the total.

## Seed data

`lib/core/database/seed.dart` runs inside the `onCreate` migration, so a database either has all seed rows or does not exist.

Single rows: `app_meta` (new `install_id`), `app_settings` (all defaults), `auth_session` (signed out). `user_account` stays empty.

Accounts (opening balance 0, opening date = the day the database is created):

| Id | Name | Type | Sort order | Default |
|---|---|---|---|---|
| `acc_cash` | Cash | cash | 0 | yes |
| `acc_savings` | Savings | savings | 1 | |
| `acc_invest` | Investments | investment | 2 | |

Categories (`sort_order` follows this order, 0 to 12):

| Id | Kind | Name | Short name | Icon key | Colour | System |
|---|---|---|---|---|---|---|
| `cat_food` | expense | Food & Dining | Food | `restaurant` | `0xFFEF6C00` | |
| `cat_transport` | expense | Transport | | `directions_car` | `0xFF1565C0` | |
| `cat_shopping` | expense | Shopping | | `shopping_bag` | `0xFF6A1B9A` | |
| `cat_health` | expense | Health | | `local_pharmacy` | `0xFFAD1457` | |
| `cat_entertainment` | expense | Entertainment | | `play_circle` | `0xFF00838F` | |
| `cat_bills` | expense | Bills & Utilities | Bills | `receipt_long` | `0xFF37474F` | |
| `cat_travel` | expense | Travel | | `flight` | `0xFF2E7D32` | |
| `cat_other` | expense | Other | | `more_horiz` | `0xFF795548` | yes |
| `cat_salary` | income | Salary | | `work` | `0xFF2E7D32` | |
| `cat_freelance` | income | Freelance | | `laptop` | `0xFF00897B` | |
| `cat_invest_income` | income | Investment Income | Investing | `trending_up` | `0xFF1565C0` | |
| `cat_gift` | income | Gifts | | `card_giftcard` | `0xFF6A1B9A` | |
| `cat_other_income` | income | Other Income | Other | `payments` | `0xFF795548` | yes |

No budgets and no transactions are seeded.

Seed ids are part of the data format: backups contain them and tests refer to them. Never rename them.

## Why it is built this way

| Decision | Reason | Record |
|---|---|---|
| Money as integer minor units | Floating point cannot represent most decimal amounts exactly; sums drift | [ADR 0004](../adr/0004-integer-money-and-local-date.md) |
| `local_date` text next to `occurred_at` | A transaction must stay in the month the user entered it in, whatever the phone's timezone later is. Text dates also compare and group correctly as strings | [ADR 0004](../adr/0004-integer-money-and-local-date.md) |
| Balances derived from a view | A stored balance can disagree with the transactions; a derived one cannot | [ADR 0005](../adr/0005-derived-account-balances.md) |
| Effective-dated budgets | Changing this month's limit must not rewrite last month's report | [ADR 0006](../adr/0006-effective-dated-budgets.md) |
| Single-user database | One device, one person; a `user_id` on every row would add risk and no value | [ADR 0003](../adr/0003-single-user-database.md) |
| Soft delete for transactions | Makes "Undo" trivial and safe; the 30-day purge keeps the file from growing forever | |
| Archive instead of delete for categories | History keeps its labels and colours | |
| `RESTRICT` foreign keys | A referenced account or category can never disappear | |
| Rules as `CHECK` constraints and triggers | The database rejects invalid rows even if a code path forgets to validate | |
| Icon keys instead of icon code points | The data stays valid when Flutter's icon font changes | |
