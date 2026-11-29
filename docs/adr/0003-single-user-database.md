# 0003. Single-user database

- Status: Accepted
- Date: 2026-11-29

## Context

The login screen of the generated UI suggests accounts in the usual sense. But the app has no backend: an "account" can only exist on the device. A phone is a personal device, and the database file is encrypted with one key held by that device.

Supporting several users in one file would mean a `user_id` on every table and in every query, with a data leak between users as the price of a single forgotten `WHERE`.

## Decision

- One database holds the data of exactly **one** user.
- No table has a `user_id` column.
- The user, the session, the settings and the install metadata are single-row tables with `id INTEGER PRIMARY KEY CHECK (id = 1)` (`user_account`, `auth_session`, `app_settings`, `app_meta`).
- Registration is allowed once per database. A second attempt fails with `AuthFailureReason.accountExists`.
- "Sign out" ends the session and keeps the data. Removing the data is a separate, explicit action ("erase everything").

## Consequences

- Queries are simpler and cannot mix users.
- The database enforces "one account" itself; no code path can create a second one.
- A backup is a backup of the whole user: it carries the account, the password hash and the settings along with the transactions.
- Two people cannot share one installation with separate data. Switching user means erase and restore.
- If multi-user or sync is ever needed, it is a schema redesign, not an extension. That is accepted.
