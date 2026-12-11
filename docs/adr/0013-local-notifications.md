# 0013. Local notifications for reminders

- Status: Accepted
- Date: 2026-12-06

## Context

Bill reminders, budget alerts and backup reminders need to reach the user when the app is closed. The app is offline by design ([0009](0009-bundled-fonts-offline-app.md)), so push notifications are out of the question.

## Decision

- Use `flutter_local_notifications` (pinned to 22.x: 23.x needs Android Gradle plugin 9 and SDK 37) with `timezone` and `flutter_timezone`. Everything is scheduled on the device, so no network is used.
- Reminders are planned by a pure function (`ReminderPlanner`) for the next 30 days and rescheduled whenever the app starts or resumes, or a rule or setting changes. Each schedule replaces the previous one.
- Scheduling is **inexact** (`inexactAllowWhileIdle`), so `SCHEDULE_EXACT_ALARM` is not requested. Reminders may arrive a few minutes late, which is acceptable.
- New Android permissions: `POST_NOTIFICATIONS` (asked at runtime on Android 13+) and `RECEIVE_BOOT_COMPLETED` (restore schedules after a reboot). The plugin also merges `VIBRATE`. All three are on the allow list in `tool/check_apk_permissions.sh`, and `INTERNET` is still rejected.
- **No amounts in notifications.** Texts name the bill or category only ("Netflix is due tomorrow", "Food & Dining is over budget"), and notifications are marked `private` so the lock screen shows only that a reminder exists.
- Budget alerts fire only when a category moves up a level (on track → near limit → over) while the app runs. The first state after startup is a baseline, so restarting the app never repeats an alert.

## Consequences

- Reminders work fully offline and survive reboots.
- If the user never opens the app, reminders beyond the 30-day horizon are not scheduled.
- Notification permission can be refused; the app then shows reminders only inside the app.
