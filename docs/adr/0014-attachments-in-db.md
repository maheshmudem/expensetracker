# 0014. Receipt photos stored inside the encrypted database

- Status: Accepted
- Date: 2026-12-06

## Context

Users want to keep a photo of a receipt with a transaction. Image files in the app's documents folder would not be encrypted by SQLite3MultipleCiphers and would not travel with backups.

## Decision

- Photos are stored as BLOBs in the `attachments` table (`transaction_id` → `transactions`, `ON DELETE CASCADE`). They are encrypted at rest with the rest of the database and are part of every `.etbak` backup.
- `image_picker` downscales to at most 1600 px and re-encodes as JPEG at quality 70 before the bytes reach the app. The database rejects anything above 2 MiB (`CHECK (length(bytes) BETWEEN 1 AND 2097152)`), and only `image/jpeg` and `image/png` are accepted.
- Android needs no camera permission, because the system camera app is used. iOS declares `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`.
- There is no OCR. Reading amounts from receipts would need an on-device ML model (about 10 MB) and can be added later.

## Consequences

- No unencrypted copies of receipts, and backups are complete.
- The database and backups grow by roughly 150–400 KB per photo. `VACUUM INTO` during backup keeps the file compact.
- Soft-deleting a transaction keeps its photos until the 30-day purge hard-deletes the row.
