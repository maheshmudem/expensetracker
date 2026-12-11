# 0007. Local account and biometric gate

- Status: Accepted, amended by [0012](0012-app-lock-pin.md) (app lock independent of biometrics, optional PIN)
- Date: 2026-11-29

## Context

The UI has a register / sign-in screen, but there is no server to authenticate against. The data is already encrypted at rest with a key in the platform keystore ([0001](0001-drift-with-sqlite3mc-encryption.md)). The questions were what the password is for, where its hash lives, and what biometrics should do.

Deriving the database key from the password would make the password a true encryption barrier, but a forgotten password would then destroy the data with no recovery, and the database could not open before the user typed it.

## Decision

- The account is **local**: name, email and an Argon2id password hash in the `user_account` row inside the encrypted database.
- The database key is independent of the password. It is random and held by the Keystore / Keychain.
- The password is an **access gate** to the UI, with a lockout after 5 consecutive failures (30 s, doubling, capped at 15 min) stored in the database.
- The session (`auth_session.is_signed_in`) is remembered across restarts.
- Biometrics are an optional, additional **UI gate**: required at cold start and after 60 s in the background. The password is the fallback. No key is bound to the biometric check.
- Enabling the lock requires one successful biometric prompt.
- The email never leaves the device and is not verified.

## Consequences

- The app works fully offline and opens its database without user input.
- Changing the password does not re-encrypt anything.
- The password and biometrics do not protect against someone who can run code as the app or read its memory; the device's own protection does. This is stated in the [threat model](../security/threat-model.md).
- There is no password reset. The only recovery is a backup, which carries the password hash of the time it was made.
- The lockout relies on the device clock.
- Without the biometric lock, a signed-in app stays open to anyone holding the unlocked phone.
- The lockout counter is shared by sign-in, unlock and password change.
