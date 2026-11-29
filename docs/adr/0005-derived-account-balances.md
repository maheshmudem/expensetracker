# 0005. Derived account balances

- Status: Accepted
- Date: 2026-11-29

## Context

An account balance can be stored in a column and adjusted on every write, or calculated from the transactions when needed.

A stored balance must be updated correctly by every create, edit, delete, undo, transfer, restore and purge. Any missed path leaves the balance permanently different from the transactions, and the user has no way to see why.

## Decision

- **No balance is stored anywhere.**
- An account has an `opening_balance_minor` and an `opening_date`.
- The view `account_movements` yields one signed row per movement: income `+`, expense `-`, transfer `-` on the source and `+` on the destination, plus the opening balance of each account.
- Every balance is `SUM(delta_minor)` over that view: per account (`accountBalances`), per account type (`assetsByType`), before a date (`balanceBefore`) or per day (`dailyMovements`).
- Soft-deleted transactions are excluded by the view.

## Consequences

- Balances cannot disagree with the transactions. Edit, delete and undo need no balance logic at all.
- A transfer contributes `-x` and `+x`, so it cannot change the total.
- The Home total and the Reports total come from the same view and are equal; a test asserts it.
- Every balance read is an aggregate over the transactions. Partial indexes on `(account_id, local_date)` and `(transfer_account_id, local_date)` support it. Performance with very large histories has not been measured.
- Correcting a balance means changing the opening balance or adding a transaction, never editing a number directly.
- Archived accounts still count in totals, because their movements still exist.
