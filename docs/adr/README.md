# Architecture decision records

Short records of the decisions that shape the code. Each has the same three parts: Context, Decision, Consequences.

| No. | Title | Status | Date |
|---|---|---|---|
| [0001](0001-drift-with-sqlite3mc-encryption.md) | Drift with SQLite3MultipleCiphers encryption | Accepted | 2026-11-29 |
| [0002](0002-riverpod-without-codegen.md) | Riverpod without code generation | Accepted | 2026-11-29 |
| [0003](0003-single-user-database.md) | Single-user database | Accepted | 2026-11-29 |
| [0004](0004-integer-money-and-local-date.md) | Integer money and local dates | Accepted | 2026-11-29 |
| [0005](0005-derived-account-balances.md) | Derived account balances | Accepted | 2026-11-29 |
| [0006](0006-effective-dated-budgets.md) | Effective-dated budgets | Accepted | 2026-11-29 |
| [0007](0007-local-account-and-biometric-gate.md) | Local account and biometric gate | Accepted, amended by 0012 | 2026-11-29 |
| [0008](0008-backup-file-format.md) | Backup file format | Accepted | 2026-11-29 |
| [0009](0009-bundled-fonts-offline-app.md) | Bundled fonts, offline app | Accepted | 2026-11-29 |
| [0010](0010-keep-presentation-folder-layout.md) | Keep the presentation folder layout | Accepted | 2026-11-29 |
| [0011](0011-recurring-materialization.md) | Recurring transactions are materialized on open | Accepted | 2026-12-06 |
| [0012](0012-app-lock-pin.md) | App lock with PIN for every user | Accepted | 2026-12-06 |
| [0013](0013-local-notifications.md) | Local notifications for reminders | Accepted | 2026-12-06 |
| [0014](0014-attachments-in-db.md) | Receipt photos stored inside the encrypted database | Accepted | 2026-12-06 |
| [0015](0015-design-tokens-dark-mode.md) | Design tokens and dark mode | Accepted | 2026-12-06 |

## Adding a record

1. Copy the structure of an existing record into `NNNN-short-title.md` with the next number.
2. Keep it short: what forced the decision, what was decided, what follows from it (good and bad).
3. Add it to the table above.
4. Never rewrite an accepted record. If a decision changes, write a new record and set the old one's status to "Superseded by NNNN".
