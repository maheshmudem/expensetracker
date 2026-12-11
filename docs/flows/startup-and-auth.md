# Startup and authentication flows

How the app decides which screen to show, from a cold start to sign-out.

Code: `lib/routes/app_gate.dart`, `lib/routes/app_routes.dart`, `lib/features/auth/application/auth_providers.dart`, `lib/features/auth/data/drift_auth_repository.dart`, `lib/features/auth/domain/auth.dart`, `lib/app.dart`.
Security background: [../security/security.md](../security/security.md).

## One value decides the route

Screens never navigate after login, logout or unlock. The router redirects on a single derived value, `AppGate`:

| Gate | Condition (checked in this order) | Route |
|---|---|---|
| `loading` | `appStartupProvider` is loading, or the splash animation has not finished | `/` (splash) |
| `startupError` | `appStartupProvider`, `settingsProvider` or `authControllerProvider` has an error | `/startup-error` |
| `loading` | settings or auth state not available yet | `/` |
| `onboarding` | `settings.onboardingSeen` is false | `/onboarding` |
| `signedOut` | `AuthStatus.noAccount` or `AuthStatus.signedOut` | `/login` |
| `locked` | `AuthStatus.locked` | `/lock` |
| `ready` | `AuthStatus.unlocked` | the main app |

`appGateProvider` computes the gate. `routerProvider` listens to it and refreshes the router on every change. `redirectFor(gate, location)` is a pure function:

- every gate except `ready` forces exactly its one route;
- `ready` leaves app routes alone, and moves the user from any gate route (`/`, `/startup-error`, `/onboarding`, `/login`, `/lock`) to Home.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> startupError: database cannot be opened
    loading --> onboarding: onboarding not seen
    loading --> signedOut: no account or signed out
    loading --> locked: session remembered and app lock on
    loading --> ready: session remembered
    onboarding --> signedOut: finished or skipped
    signedOut --> ready: register or sign in
    ready --> locked: auto-lock
    locked --> ready: biometric, PIN or password
    locked --> signedOut: sign out
    ready --> signedOut: sign out
    startupError --> loading: try again, restore or erase
    ready --> loading: restore or erase reopens the database
```

## `AuthStatus`

`AuthController` (an `AsyncNotifier<AuthStatus>`) owns the sign-in state. The database only stores "account exists" and "signed in"; `locked` exists in memory only.

```mermaid
stateDiagram-v2
    [*] --> noAccount: no user_account row
    [*] --> signedOut: account exists, is_signed_in false
    [*] --> unlocked: is_signed_in true, app lock off
    [*] --> locked: is_signed_in true, app lock on
    noAccount --> unlocked: register
    signedOut --> unlocked: signIn
    unlocked --> locked: lock
    locked --> unlocked: unlockWithBiometric, unlockWithPin or unlockWithPassword
    unlocked --> signedOut: signOut
    locked --> signedOut: signOut
```

`AuthController.build` waits for `appStartupProvider` (which opens the database, purges old deleted rows, materializes due recurring transactions and schedules local reminders), asks the repository for the stored status, and turns a remembered session into `locked` when `app_lock_enabled` is true. A cold start therefore always locks when app lock is on, whether or not biometrics are enabled.

`lock()` does nothing unless the state is `unlocked`.

## First launch

```mermaid
sequenceDiagram
    actor U as User
    participant R as Router
    participant G as appGateProvider
    participant DB as Database
    participant ON as OnboardingScreen
    participant LG as LoginScreen
    participant AC as AuthController
    participant REPO as AuthRepository

    U->>R: open app
    R->>G: gate
    G-->>R: loading, show splash
    Note over DB: no key, no file. New key, new database, seed rows
    G-->>R: onboarding
    R->>ON: show
    U->>ON: Skip or finish the last page
    ON->>DB: setOnboardingSeen
    DB-->>G: settings stream emits
    G-->>R: signedOut
    R->>LG: show, Register mode because status is noAccount
    U->>LG: name, email, password
    LG->>AC: register
    AC->>REPO: register
    REPO->>REPO: validate, hash password with Argon2id
    REPO->>DB: insert user_account, set is_signed_in in one transaction
    REPO-->>AC: Ok
    AC-->>G: unlocked
    G-->>R: ready
    R->>R: redirect from login to Home
```

Registration rules (`AuthRules`): name 1 to 60 characters, a syntactically valid email of at most 254 characters, password 8 to 128 characters. Only length is checked for the password. A second registration on the same device fails with `AuthFailureReason.accountExists`.

## Returning user

```mermaid
sequenceDiagram
    participant R as Router
    participant S as appStartupProvider
    participant AC as AuthController
    participant DB as Database

    R->>S: start
    S->>DB: open with the stored key, migrate if needed
    S->>DB: purge transactions deleted over 30 days ago
    S->>DB: materialize due recurring rules & reschedule local reminders
    AC->>DB: read user_account and auth_session
    alt signed in, app lock off
        AC-->>R: unlocked, go to Home
    else signed in, app lock on
        AC-->>R: locked, go to the lock screen
    else not signed in
        AC-->>R: signedOut, go to Login in Sign-in mode
    end
```

## Sign-in with lockout

```mermaid
sequenceDiagram
    actor U as User
    participant LG as LoginScreen
    participant AC as AuthController
    participant REPO as DriftAuthRepository
    participant DB as user_account

    U->>LG: email and password
    LG->>AC: signIn
    AC->>REPO: signIn
    REPO->>DB: read row
    alt lockout_until is in the future
        REPO-->>LG: Err lockedOut, with the remaining wait
    else not locked out
        REPO->>REPO: verify password hash, always, even if the email is wrong
        alt email and password match
            REPO->>DB: failed_attempts = 0, lockout_until = null, rehash if parameters are outdated
            REPO->>DB: auth_session.is_signed_in = true
            REPO-->>AC: Ok
            AC-->>LG: state unlocked, router goes to Home
        else mismatch
            REPO->>DB: failed_attempts + 1, set lockout_until from AuthRules.lockoutFor
            REPO-->>LG: Err invalidCredentials
        end
    end
```

Points worth knowing:

- A wrong email and a wrong password give the same message ("Incorrect email or password.") and take the same time, because the hash is always computed.
- The email comparison ignores case.
- During a lockout even the correct password is refused.
- The lockout schedule (`AuthRules.lockoutFor`):

  | Consecutive failures | Blocked for |
  |---|---|
  | 1 to 4 | not blocked |
  | 5 | 30 s |
  | 6 | 1 min |
  | 7 | 2 min |
  | 8 | 4 min |
  | 9 | 8 min |
  | 10 or more | 15 min |

- The counter and the lockout are shared by `signIn`, `verifyPassword`, `verifyPin`, `setPin` and `changePassword`.
- The lockout compares against the device clock. Changing the clock can end it early (see [../security/threat-model.md](../security/threat-model.md)).
- There is no password reset. The "Forgot your password?" dialog on the login screen explains that the only ways forward are restoring a backup or reinstalling.

## Biometric lock and unlock

Turning the lock on (`setBiometricLock` in `auth_providers.dart`) requires that biometrics are available and that one prompt succeeds first. The user cannot enable a lock they are unable to open. The setting is `app_settings.biometric_enabled`.

```mermaid
sequenceDiagram
    actor U as User
    participant LS as LockScreen
    participant AC as AuthController
    participant BIO as BiometricAuth
    participant REPO as AuthRepository

    Note over LS: shown whenever the gate is locked
    LS->>AC: unlockWithBiometric, once, right after the first frame
    AC->>BIO: authenticate
    alt prompt passes
        BIO-->>AC: true
        AC-->>LS: state unlocked, router goes to Home
    else prompt fails or is cancelled
        BIO-->>AC: false
        AC-->>LS: Err biometricUnavailable
        LS->>LS: show the message and the password field
        U->>LS: password
        LS->>AC: unlockWithPassword
        AC->>REPO: verifyPassword, same lockout rules as sign-in
        alt correct
            REPO-->>AC: Ok
            AC-->>LS: state unlocked, router goes to Home
        else wrong
            REPO-->>LS: Err invalidCredentials or lockedOut
        end
    end
```

The lock screen also offers "Unlock with biometrics" again, "Use password instead" and "Sign out".

The biometric check gates the user interface only. It does not release any key: the database is already open. See [ADR 0007](../adr/0007-local-account-and-biometric-gate.md).

## Auto-lock after backgrounding

`_AppState` in `lib/app.dart` observes the app lifecycle.

```mermaid
sequenceDiagram
    participant OS as Operating system
    participant APP as App widget
    participant AC as AuthController
    participant R as Router

    OS->>APP: inactive
    APP->>APP: show the privacy cover
    OS->>APP: paused or hidden
    APP->>APP: remember the time, keep the cover
    OS->>APP: resumed
    APP->>APP: remove the cover, refresh todayProvider
    alt biometric lock on and away for at least auto_lock_seconds
        APP->>AC: lock
        AC-->>R: locked, go to the lock screen
    else
        Note over APP: nothing else happens
    end
```

- `auto_lock_seconds` is configurable in Settings › Security (immediately, 30 s, 1, 5 or 15 min; default 60 s).
- App lock (`app_lock_enabled`) works for every user, with PIN, password or biometrics ([ADR 0012](../adr/0012-app-lock-pin.md)).
- On resume, if the calendar day changed, due recurring rules are materialized and local reminders are rescheduled.
- Time is measured from the first `paused` or `hidden` event. `inactive` alone (for example a system dialog) only shows the cover.
- After unlocking, the user lands on Home, not on the screen they left.
- The privacy cover is an opaque green screen with a lock icon. It keeps the content out of the iOS app-switcher snapshot. Android uses `FLAG_SECURE` for the same purpose.

## Sign-out

```mermaid
sequenceDiagram
    actor U as User
    participant UI as Profile or Lock screen
    participant AC as AuthController
    participant REPO as AuthRepository
    participant R as Router

    U->>UI: Sign out
    UI->>AC: signOut
    AC->>REPO: signOut
    REPO->>REPO: auth_session.is_signed_in = false, signed_in_at = null
    REPO-->>AC: Ok
    AC-->>R: signedOut, go to Login
```

Signing out ends the session only. All data stays on the device and the database stays open and encrypted on disk. To remove the data, use "erase" ([backup-and-recovery.md](backup-and-recovery.md)).

## When the database cannot be opened

If `DatabaseOpener.open` fails, `appStartupProvider` has an error, the gate becomes `startupError` and the router shows the startup-error screen. That path is described in [backup-and-recovery.md](backup-and-recovery.md#startup-error-screen).

## Tests

`test/app/auth_flow_test.dart` covers the `redirectFor` table, first launch, a remembered session, wrong then right password, both biometric outcomes and the startup-error screen. `test/features/auth_repository_test.dart` covers the repository, the hasher and the lockout schedule.
