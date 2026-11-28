# Project Memory

## Project

Pacevyn (formerly FlowDay) is an iPhone daily planner for a calm, low-setup capture and replan loop. Preserve the iPhone target and bundle identifier in project.yml. The source folder retains its starter name, `I m here to help name you`. The user wants a distinctive App Store name, original icon, production privacy readiness and simulator end-to-end testing.

## Decisions

- Initial approved scope is `.superapp/plans/current.md`. The user subsequently requested continued development and production preparation, expanding the local app with Inbox, Upcoming, Settings, private local reminders, JSON backup export/import, data deletion, in-app privacy policy and planning help.
- Brand is Pacevyn, pronounced pace-vin. Public exact-name searches showed no exact match in US, GB, India or Australia; this is not a reservation, trademark clearance or global guarantee. Original icon: forest-green background, ivory sculptural path/p mark and apricot sun.
- Local-only; no account, AI, imported calendar, ads, tracking, paid gates or automatic sync. Reminders use UserNotifications only; no push server. Do not connect Cloud for these explicitly single-device features.
- SwiftData versioned schema stores tasks, fixed commitments, task blocks, preferences, proposals and latest undo. Explicit saves with rollback; never reset data after storage failure.
- Start empty. Example tasks and commitments are inserted only via “Try an example day” and only into an empty planner.
- Defaults: 09:00–17:00 planning hours, 30-minute tasks, 15-minute suggested starts, whole tasks. Workday/evening presets and default duration are editable.
- Bounded English capture recognizes today/tomorrow and numeric minute/hour durations. Interpretations are reviewable, uncertain text is retained, due dates never imply scheduled starts.
- Deterministic scheduler protects completed work, locks and commitments. Stale reviews are rejected; partial acceptance is overlap-checked against retained blocks. Unfit tasks stay visible. Open timeline gaps support explicit tap-to-place.
- Persisted undo deltas cover placements and availability changes including deferral/return to Today. Old payloads decode missing optional availability fields. Undo preserves task edits/completion and newer commitments, and rejects restoration outside changed planning hours.
- Reminders are opt-in at task starts, generic with no task title on the Lock Screen, default quiet hours 21:00–08:00, optional 10-minute snooze and a 5-second test notification. App refresh schedules up to 60 upcoming task starts; permission denial never blocks planning. Small reminder preferences use app-only UserDefaults with CA92.1 in PrivacyInfo.xcprivacy.
- Backups use versioned JSON and explicit merge confirmation. Existing task/commitment IDs are retained, duplicates skipped, conflicting task blocks remain unscheduled, overlapping imported commitments reject the transaction. Export and import share a 5 MB bound. Delete-all clears planner content/history and reminders; exported files and Apple backups remain user-managed.
- Sage/forest/ivory palette with peach commitments, system fonts, adaptive dark colors and native controls.
- App Store metadata cannot be attached until an App Store record exists. Public privacy-policy URL and genuine developer support contact must be supplied; never fabricate either or claim the app is submitted.

## Pitfalls

- Imported calendars, routines, billing, account/sync, widgets and AI remain outside this release. Public name searches do not prove global availability or reserve a name.
- Use absolute Dates and calendar-aware day boundaries; don't assume a day is 24 hours. Time-zone changes preserve actual block times and invalidate old proposals. Rounding must not jump backwards in repeated hours.
- Never silently add sample content or replace undecodable persistence/undo data.
- Local notification reconciliation, test reminders and background snoozes share a serialized queue. Snoozes carry original start/end times and are retired when a task is completed, deleted, deferred, unscheduled or moved. Cleanup invalidates in-flight additions. Hydrate reminder placement snapshots when opening the repository, including background launches.
- Separate a failed save from a failed post-save refresh: never invite duplicate retries for a change already committed. Fetch display snapshots atomically; if refresh fails, suspend further edits and reminders until the store can be reopened.
- Pure scheduling/capture/value models are shared by the app and a dependency-free Swift package test target. SwiftData and notification delivery require simulator/device checks rather than Linux tests.
