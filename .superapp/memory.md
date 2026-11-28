# Project Memory

## Project

FlowDay is an iPhone daily planner for a calm, low-setup capture and replan loop. SwiftUI and XcodeGen; preserve the target and bundle identifier in project.yml. The source folder retains its starter name, `I m here to help name you`.

## Decisions

- Approved scope is `.superapp/plans/current.md`, Now only. One Today screen with focused capture, task editing, commitments, replan review, and day-settings sheets.
- Local-first with no account, AI, calendar import, reminders, subscription gate, or Cloud in the first build.
- SwiftData versioned schema stores tasks, fixed commitments, task blocks, preferences, proposals, and the most recent undo snapshot. Explicit saves with rollback; never reset data after a storage failure.
- Start empty. Example tasks and local commitments are inserted only through the user's “Try an example day” action and only into an empty planner.
- Defaults: 09:00–17:00 planning hours, 30-minute tasks, 15-minute suggested starts, whole tasks. Planning hours and default duration are editable.
- Bounded English date capture recognizes today/tomorrow and numeric minute/hour durations. Interpretations are reviewable, uncertain text is retained, due dates never imply scheduled starts.
- Deterministic scheduler works around completed work, locked blocks and commitments. Revisions reject stale reviews. Partial acceptance is overlap-checked against unchanged blocks; unfit tasks stay visible.
- Replan and manual placement record persisted undo deltas. Undo changes placement only, preserving task edits and completed work, and won't overwrite newer commitments.
- Sage/forest/ivory palette with peach commitments, system fonts, adaptive dark colors and native controls.

## Pitfalls

- Imported calendars, notifications, routines, billing, sync, widgets and full Upcoming are Next/Later, not part of the approved first build.
- Time intervals use absolute Dates and Calendar day boundaries; don't assume a day is 24 hours. Time-zone changes preserve actual block times and invalidate previous proposals.
- Never silently add sample content or replace undecodable persistence/undo data.
