# 0004. Integer money and local dates

- Status: Accepted
- Date: 2026-11-29

## Context

Two classic sources of wrong numbers in finance apps:

- **Floating point money.** `0.1 + 0.2` is not `0.3` in binary floating point. Sums over many transactions drift, and comparisons such as "spent 80% of the limit" flip on rounding. The generated UI used `double` amounts.
- **Timestamps as dates.** A transaction entered at 23:30 on 31 July belongs to July for the user. If only a UTC instant is stored, travelling or changing the phone's timezone can move it into August in every monthly report.

## Decision

Money:

- Store and compute money as `INTEGER` **minor units** (cents). Names end in `_minor` / `Minor`.
- Parse input with `MoneyParser` (string arithmetic, no `double`), format with `MoneyFormatter`.
- A `double` appears only when a value is handed to the chart library (`MoneyFormatter.toMajor`).
- `amount_minor` is always positive; the transaction type gives the direction.

Dates:

- Store two values per transaction: `occurred_at` (unix seconds, UTC) for ordering and display, and `local_date` (`TEXT`, `YYYY-MM-DD`) for the calendar day the user saw.
- All period maths (month totals, budgets, trends) uses `local_date` and `YearMonth`, with half-open ranges `[first day, first day of next month)`.
- All other timestamps are unix seconds in UTC.

## Consequences

- Totals are exact. Thresholds are integer comparisons (`spent * 100 >= limit * 80`).
- A transaction never changes month, whatever happens to the timezone.
- Text dates sort and group correctly as strings, and the range queries use plain indexes.
- One currency per database: the minor unit depends on the currency's decimals, so switching between a 2-decimal and a 0-decimal currency is blocked once transactions exist. There is no currency conversion.
- `local_date` and `occurred_at` are redundant and must be written together; `DriftTransactionRepository` derives `local_date` from `occurredAt` in one place.
- Enforced by `tool/forbidden_patterns.sh` (`double.parse`, `DateTime.now()`), the architecture test (no `double` money) and `CHECK` constraints on the date format.
