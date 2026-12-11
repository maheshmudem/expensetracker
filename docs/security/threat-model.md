# Threat model

What the app protects, against whom, and where the protection ends. The implementation details are in [security.md](security.md).

Scope: one person's financial records on their own phone. The app has no server and no network access, so there is no remote attack surface of its own. The threats are local: the device, other apps, exported files and people nearby.

Read this together with the limits in the [README](../../README.md#current-limitations): none of this has been verified on a real device yet.

## Assets

| Asset | Where it lives | Sensitivity |
|---|---|---|
| Transactions (amounts, merchants, notes, dates), accounts, balances, budgets | Encrypted database file in the app's support directory | High |
| Name and email of the user | Same database | Medium |
| Password hash | Same database (`user_account.password_hash`) | High |
| Database key (32 random bytes) | Android Keystore / iOS Keychain, entry `db_key_v1` | Critical: whoever has key and file has everything |
| Backup files (`.etbak`) | Wherever the user saves or sends them | High, protected by the passphrase |
| CSV exports | Wherever the user saves or sends them | High, **not protected** |
| Backup passphrase, account password | In the user's head | Critical; the app stores neither |

## Who we defend against

| # | Adversary | Capability assumed |
|---|---|---|
| 1 | Finder or thief of the phone | Has the device, possibly powered on and locked; can copy storage with tools; does not know the device PIN or the app password |
| 2 | Another app on the same device | Runs in its own sandbox without root; can request screenshots or screen recording, read shared storage, read the system log on old or debug-enabled devices |
| 3 | Someone who obtains a backup file | Has the `.etbak` file (cloud drive, email, shared folder) and unlimited offline time; does not know the passphrase |
| 4 | Someone looking at the screen | Shoulder surfing, or picking up the unlocked phone and looking at the app switcher |
| 5 | The spreadsheet of a CSV recipient | The CSV is opened in a spreadsheet that would execute a cell starting with `=` as a formula |
| 6 | A hostile file given to the user | A crafted file offered for "restore" |

## What is protected, and how

### 1. Lost or stolen phone

| Threat | Protection |
|---|---|
| Reading the database file from storage | The file is encrypted with SQLite3MultipleCiphers. Without the key it is noise; a test checks that the file on disk contains no plaintext |
| Getting the key | It exists only in the Keystore / Keychain, never in the database, logs or backups. On iOS it is marked "this device only" |
| Shipping an unencrypted build by mistake | `applyKey` refuses to continue when the cipher is not linked; the app shows the startup-error screen instead of storing plaintext |
| Guessing the app password in the UI | Argon2id hash; after 5 consecutive failures sign-in is blocked for 30 s, doubling up to 15 min |
| Restoring the data from a cloud backup of the phone | Android Auto Backup and device-to-device transfer are disabled for the app; the iOS Keychain item does not sync |
| Opening the app on a phone that is already unlocked | Optional biometric lock with auto-lock after 60 s in the background |

### 2. Another app on the device

| Threat | Protection |
|---|---|
| Reading the database or the key | OS sandbox plus encryption at rest; the key is in the Keystore / Keychain |
| Screenshots, screen recording, recent-apps thumbnail | Android: `FLAG_SECURE` on the activity. iOS: an opaque cover is drawn while the app is not active |
| Reading secrets from the system log | `AppLogger` logs nothing in release builds; rules forbid logging user data in debug builds; `print` and SQL statement logging are blocked by a CI check |
| Data sent over the network | No `INTERNET` permission in the release manifest; a CI gate fails the build if any plugin adds one; network client code is blocked by a CI check |
| Plaintext leftovers | Nothing is stored in `SharedPreferences`; plaintext CSV exports are written to the app's private temporary folder, and `BackupController.cleanExports` deletes them after sharing |

### 3. Someone with the backup file

| Threat | Protection |
|---|---|
| Reading the backup | The payload is a database encrypted with a key derived from the passphrase by Argon2id (19 MiB memory, 2 iterations, random 16-byte salt per file) |
| Learning the device key from a backup | The device key is never in the file; the copy is re-keyed before it is written |
| Trivial passphrases | A minimum of 10 characters, typed twice |

The header (format version, schema version, creation time, KDF parameters, salt) is readable by design and contains no user data.

### 4. Shoulder surfing and the app switcher

| Threat | Protection |
|---|---|
| Content visible in the app switcher | Privacy cover (iOS) and `FLAG_SECURE` (Android) |
| Someone opening the app after the owner left it | App lock (PIN, password or biometrics), if enabled: required at cold start and after the chosen delay in the background (immediately to 15 min) |
| Password read from the screen | Password fields are obscured by default |
| Amounts read over the shoulder in public | Privacy mode masks every displayed amount |
| Reminder text on the lock screen | Notifications never contain amounts and are marked private |

### 4b. Receipt photos

| Threat | Protection |
|---|---|
| Photos readable by other apps or file browsers | Stored only as BLOBs in the encrypted database; no files on disk |
| Huge images filling the database | Downscaled to 1600 px, JPEG quality 70; database `CHECK` rejects anything above 2 MiB |

### 5. Malicious content in a CSV export

A merchant or note can contain text such as `=HYPERLINK(...)`. `CsvEncoder` prefixes any cell that starts with `=`, `+`, `-`, `@`, tab or carriage return with an apostrophe (plain numbers excepted), so a spreadsheet shows it as text.

### 6. Hostile restore file

| Threat | Protection |
|---|---|
| A file that is not a backup | Magic bytes, header length (max 4096 bytes) and JSON shape are checked first |
| A header that demands huge Argon2 parameters to exhaust memory or time | Bounds: memory at most 262144 KiB, iterations at most 10 |
| A damaged or foreign database | `PRAGMA integrity_check` and a check for the `app_meta` table before anything replaces the live data |
| A failed restore destroying the existing data | The live file is only swapped after verification and is renamed back if the new one does not open |

## Not protected against

Be honest about these with users and in reviews.

| Situation | Why | Mitigation available |
|---|---|---|
| **Unlocked phone, app open or in the background, app lock off** | Without the lock the session stays signed in; anyone holding the unlocked phone sees everything | Enable the app lock (PIN or biometrics); rely on the device lock |
| **Rooted or jailbroken device, or malware with live memory access** | While the app runs, the key and the decrypted data are in process memory; root can also query the Keystore as the app. The app only shows a best-effort warning | None in the app beyond the warning |
| **A guessed 4-digit PIN** | 10,000 combinations; trivial and sequential PINs are refused and the shared lockout slows guessing to hours | Use 6 digits or biometrics |
| **Forgotten password** | There is no server and no reset. The password hash is the only reference | Restore a backup made earlier (it carries the password of that time), or erase |
| **Forgotten backup passphrase** | The passphrase is not stored anywhere; the backup cannot be opened | None |
| **Weak passphrase chosen by the user** | Only the length (10) is enforced. Argon2id slows guessing but cannot save a guessable passphrase from an offline attack | Choose a long passphrase |
| **Clock tampering against the lockout** | `lockout_until` is compared with the device clock. Setting the clock forward ends a lockout early | The Argon2id cost per guess still applies |
| **The app password as an encryption barrier** | The password and the biometric check gate the UI only. The database key is released by the Keystore to the app without them. Someone who can run code as the app does not need the password | Device lock and device encryption |
| **The plaintext CSV once exported** | It is an ordinary file in whatever app received it | Share it only where it should go; prefer the encrypted backup |
| **The backup file once shared** | Its confidentiality rests entirely on the passphrase | Strong passphrase |
| **Lost key with no backup** | If the Keystore entry is lost while the file remains, nobody can decrypt the file | Make backups |
| **A reinstall on Android** | Auto Backup is off, so uninstalling deletes the data | Make a backup first |
| **Screenshots and screen recording on iOS while the app is active** | iOS has no equivalent of `FLAG_SECURE`; only the app-switcher snapshot is covered | None in the app |
| **Tampering with the backup header** | The header is not authenticated. Changing it can only make the restore fail | None needed |
| **Someone who knows the device PIN** | They can add their own fingerprint or face and pass the biometric prompt | Device-level concern |
| **Supply chain** | A malicious dependency would run inside the app. Dependabot, OSV-Scanner, the lockfile and the permission gate reduce, but do not remove, this risk | Review dependency updates |

## Assumptions

- The operating system's sandbox, Keystore / Keychain and biometric stack work as documented.
- The user sets a device lock.
- The SQLite3MultipleCiphers library and the `hashlib` Argon2id implementation are correct.
- Release builds are made with the release checklist in [security.md](security.md) (own signing key, own application id, obfuscation).

## Review triggers

Update this document when any of these change: a new permission, a new dependency that touches storage, network or files, a new export or import format, any change to key handling, hashing parameters, the lock logic or the Android/iOS manifests.
