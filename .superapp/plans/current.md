---
title: FlowDay — an offline capture, plan, and replan loop
status: approved
updatedAt: 2026-11-28T16:21:42.279Z
approvedAt: 2026-11-28T16:21:42.279Z
proposal:
  messageId: chm_01m8hf0bd6ecr9y9x253d5fb3p
  toolCallId: call_a1e4d940e2665318b52c0ed5a38d334d
---
FlowDay will turn one-line thoughts into a realistic plan for Today, then help users recover from interruptions without losing tasks or moving locked commitments.

**Confirmed from your brief**
- iPhone app for busy workers first, with students and users seeking a calmer, accessible experience also supported.
- Instant capture without required categories or duration; an editable timeline; deterministic, explainable scheduling; user-approved replanning and undo.
- Local ownership and offline task editing, with no required login, AI, or server call.
- Optional calendar access, reminders, routines, and later connected features; no silent calendar edits or behavioral advertising.
- FlowDay is the working title; final name and positioning remain open.

**Proposed defaults, not confirmed decisions:** native Apple-style light/dark appearance using system colors; editable planning hours of 9:00–17:00; a 30-minute default task duration; 15-minute suggested start increments; tasks stay whole rather than being automatically split. The device’s current time zone is used initially. Custom branding, billing markets, free replan limits, and AI policy remain later decisions.

## Now

### One complete local loop
**Capture → propose today’s plan → review and accept → replan unfinished work → undo.** The first build implements this flow only, using one Today screen and focused sheets. It does not implement the entire 9–14 week roadmap.

**Today**
- Show a time-based timeline, up to three task priorities, and an unscheduled queue.
- Keep a prominent capture action and a Replan action available without navigating through a task system.
- Support editing, completion, deferral, locking, and tap-to-move scheduling. Drag scheduling follows later; tap controls keep the first flow accessible.
- Allow locally entered fixed commitments, such as a meeting or school pickup. These are hard constraints, not imported calendar events.
- Start empty, with quick capture and an optional “Try an example day” action. Example tasks and blocks are editable, saved locally, and removable; they are never inserted automatically.

**Capture sheet**
- One text field saves a task without requiring metadata.
- Recognize a bounded set of on-device date and duration expressions, such as “tomorrow” or “30 minutes.” Show interpretations as editable chips rather than pretending every sentence can be understood.
- Keep uncertain text intact and expose manual date correction. Distinguish a due date from a scheduled start time.
- Offer optional urgency, duration, and energy edits without interrupting fast capture.

**Deterministic planning and review**
- Find available intervals inside editable planning hours, excluding fixed commitments and locked task blocks.
- Prioritize unfinished work using due date, importance, duration fit, and explicitly supplied energy preferences, with stable tie-breakers. Do not infer a person’s energy or health.
- Avoid proposing work in the past. Deadlines never override hard constraints or justify overlapping blocks.
- Explain each proposed placement in plain language, for example: “Fits this 30-minute gap before your deadline; your locked meeting stays unchanged.”
- Present before/after changes, conflicts, and tasks that cannot fit. Users can accept all, adjust selected changes, or cancel.
- Replan preserves completed work, locked blocks, and fixed commitments. Work that cannot fit stays visible with an honest explanation and a deferral option.
- Applying a proposal requires approval. Provide undo for the most recent accepted schedule change, including after relaunch.

**Local ownership**
- Tasks, constraints, preferences, accepted blocks, and undo history persist on the device.
- A small day-settings sheet lets users change planning hours and default duration without requiring full onboarding.
- Use calm language: unfinished tasks are work to reconsider, not failures. Large text and VoiceOver actions inform the layout from the start.

### Implementation steps
1. **Create the app foundation.** `project.yml` currently defines an iPhone-only Swift 6 app targeting iOS 17, and the source folder contains no Swift app implementation. Add a SwiftUI entry point and update the display name to FlowDay through `project.yml` and `I m here to help name you/Info.plist`, preserving the existing bundle identifier and project wiring.
2. **Add local persistence.** Use SwiftData behind `TaskRepository` and `ConstraintStore`. Under `I m here to help name you/`, introduce models for `Task`, `TaskBlock`, `TimeConstraint`, `UserPreferences`, `ReplanProposal`, `ProposalChange`, and schedule snapshots. Use stable IDs, explicit time-zone handling, and schedule revisions so future sync can replace repository storage rather than the UI or scheduler.
3. **Implement capture.** Add `Services/CaptureParser.swift` with `capture(text) → TaskDraft + unresolvedFields`; keep parsing independent of views and persist only the user-approved interpretation.
4. **Implement scheduling.** Add a pure-Swift `Services/SchedulingEngine.swift` that returns a proposal, explanations, and conflicts without modifying stored tasks. Model imported calendars as a future constraint source; no EventKit access is needed now.
5. **Build the focused interface.** Add `Views/TodayView.swift`, `CaptureSheet.swift`, `TaskEditorSheet.swift`, `ReplanReviewSheet.swift`, and `DaySettingsSheet.swift`, using native SwiftUI controls and shared local state.
6. **Apply changes safely.** Add `Services/HistoryUndo.swift`. `proposePlan(date, constraintsVersion)` records the input revision; `applyProposal(proposalId, acceptedChanges)` rejects stale proposals and saves accepted changes together; `undoSchedule(version)` restores schedule placement without reversing unrelated task edits or completions.
7. **Keep future integrations isolated.** Define repository and scheduler contracts now, but do not add placeholder account screens, billing gates, remote calls, or unused integration modules.

### Material risks and boundaries
- **Misleading capture:** ambiguous dates remain reviewable; a title-only task must always be saveable.
- **Overbooked days:** never fabricate available time, drop tasks, or overwrite locked items. Changed inputs require a fresh proposal.
- **Time changes:** use calendar-aware day boundaries and absolute block intervals, not an assumption that every day is exactly 24 hours; flag invalid or overlapping placements when the time zone changes.
- **Scope pressure:** calendar conflict detection in this build covers locally entered commitments only. Imported events, notifications, routines, purchases, and sync are explicitly outside Now.
- **Validation:** capture speed and retention targets are goals from your brief, not outcomes established by the first build.

## Next

These are follow-on outcomes, ordered by dependency. They are not included in the first build.

1. **Enable Cloud when connected features are requested** — unlock secure hosted AI, optional server-backed accounts/sync, and consented beta measurement while keeping the local planning loop usable without it.
   - **Optional server-backed account and sync:** users who choose the managed-cloud path can access their own tasks across devices without making sign-in mandatory for everyone.
   - **Optional hosted suggestions:** users explicitly choose what planning data is sent; suggestions disclose their source and never replace the deterministic engine or apply themselves.
   - **Privacy-preserving beta measurement:** consented activation and replan counters support retention learning without uploading task titles or private calendar contents.
2. **Quick onboarding and full preferences** — users can skip setup or adjust work hours, optional wake/sleep times, energy preferences, quiet hours, and defaults later.
3. **Inbox and Upcoming** — users can browse unscheduled work and the week ahead, filter tasks, schedule selections, and bulk defer without creating projects or folders.
4. **Calendar overlay** — consented EventKit reading displays recurring meetings as protected constraints, handles revoked access gracefully, and never writes events; on iOS 17, reading uses full-access permission rather than a read-only permission scope.
5. **Complete timeline interaction** — users gain drag placement alongside accessible tap controls, with explicit warnings for manual conflicts.
6. **Gentle reminders** — optional local notifications offer snooze and quiet hours, update after accepted schedule changes, and remain nonessential when permission is denied or Focus silences delivery.
7. **Routine templates** — users create weekday-aware routines, pause them, and skip occurrences without generating an unlimited overdue backlog.
8. **Backup, export, and deletion** — users can export readable task data, restore supported backups, and delete their data independently of subscription status.
9. **Optional device sync** — users can opt into cross-device ownership; confirm the brief’s CloudKit option versus managed Cloud before implementation, with offline edits and conflict handling preserved.
10. **Free/Pro rules and billing markets** — define the replan quota, trial experiment, currency, and lifetime-local scope before configuring the proposed 3.99 monthly, 29.99 annual, or optional 59.99 lifetime products.
11. **Paywall and subscription management** — after demonstrated value, users see clear recurring terms and feature comparisons, purchase or restore through StoreKit 2, manage cancellation, and retain readable/exportable tasks when Pro expires; associate and audit the connected RevenueCat catalog before any configuration changes.
12. **Optional on-device model help** — assess device support and privacy before adding user-enabled suggestions; unsupported devices retain the full deterministic experience.
13. **Release readiness** — accessibility, safe migrations, DST and constraint edge cases, revoked permissions, offline entitlements, and billing recovery receive the release checks specified in your brief.
14. **Beta validation** — interviews and a 30–50 person TestFlight cohort evaluate sub-five-second capture, first-three-tasks-plus-plan activation, successful replans, D7/D28 retention, and the 35% week-four return target before paid promotion.
15. **Launch materials** — publish the privacy/calendar FAQ, scheduling explanation, paywall terms, landing-page demo, and short workflow videos; paid acquisition follows credible retention evidence.

## Later

- Widgets and App Intents that expose only FlowDay actions, followed by Mac and Apple Watch experiences as separate platform additions.
- Opt-in adaptive heuristics, human-readable coaching, and collaboration after the single-user loop demonstrates sustained value.
- Calendar write-back only as a separate, explicitly confirmed action with appropriate permission disclosure.
- Broader date-language support, richer scheduling strategies, and future integrations when evidence justifies their complexity.
- No medical or diagnostic claims, workplace surveillance, behavioral ads, complex project management, mandatory AI, or autonomous third-party calendar edits.
