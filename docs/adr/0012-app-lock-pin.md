# 0012. App lock with PIN for every user

- Status: Accepted
- Date: 2026-12-06
- Amends: [0007](0007-local-account-and-biometric-gate.md) (the lock is no longer tied to biometrics)

## Context

In schema v1 the lock on cold start and after time in the background only existed when biometrics were enabled. Users without biometric hardware, or who prefer not to use it, had no automatic lock. Typing the full password on every return is slow, so people turned the lock off.

## Decision

- A separate setting `app_settings.app_lock_enabled` turns the lock on. The migration to v2 sets it to the previous `biometric_enabled` value, so existing users keep their behaviour.
- `auto_lock_seconds` is now user-configurable: immediately, 30 s, 1, 5 or 15 minutes.
- Unlock methods: the account password (always), an optional **PIN** (4–6 digits, no repeated or sequential digits) and optional biometrics. Enabling biometrics enables the lock; disabling the lock disables biometrics.
- The PIN is hashed with Argon2id exactly like the password and stored in `user_account.pin_hash`. Setting it requires the account password.
- PIN and password failures share one counter and the same exponential lockout (5 attempts, then 30 s doubling to 15 min).
- Like the password, the PIN is a **UI gate**. The database key stays random and in the platform keystore.

## Consequences

- Every user can have a fast, automatic lock.
- A 4-digit PIN is weak against someone who can attack the hash offline. That attacker would first need the encrypted database and its keystore-bound key, at which point the PIN no longer matters. Against someone holding the phone, the lockout limits guessing.
- A forgotten PIN is not a problem: the password unlocks too, and signing in again with the password always works.
