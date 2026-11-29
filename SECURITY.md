# Security policy

ExpenseTracker stores personal financial data on the user's device. Reports of security problems are welcome.

## Reporting a vulnerability

Please **do not open a public issue** for a security problem.

Use GitHub's private vulnerability reporting on this repository: open the **Security** tab and choose **Report a vulnerability**. The report is visible only to the maintainers.

Include, as far as you can:

- what is affected (file, feature, build type, Android or iOS);
- how to reproduce it, or a proof of concept;
- what an attacker gains, and what they need to have first (physical access, a backup file, another app on the device ...);
- the commit or version you tested.

Do not include real financial data or real credentials in a report.

## Supported versions

Only the latest version is supported. No version has been released yet; until then, "latest" means the head of the main branch. Fixes are not back-ported.

## Scope

In scope: anything that exposes or corrupts the data the app protects, or weakens a protection described in the security documents. Examples: reading the database without the key, bypassing the lock screen or the lockout, recovering data from a backup without the passphrase, a restore that damages existing data, user data in logs, an unexpected permission or network access.

Known limits are documented and are not vulnerabilities by themselves. See the "Not protected against" section of the threat model, for example a rooted device, an unlocked phone without the biometric lock, or the plaintext CSV export once it has left the app.

## More information

- [docs/security/threat-model.md](docs/security/threat-model.md): what is protected, against whom, and what is not.
- [docs/security/security.md](docs/security/security.md): how the protections are implemented, the automated gates and the release checklist.
