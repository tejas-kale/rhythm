# Rhythm v2 spec

Rhythm is a personal, single-user native SwiftUI app for iPhone and Mac focused on eating rhythm, urges, portion ratings, and weekly movement. The v2 spec replaces the v1 scope from [Health Tracker v1 Spec](https://github.com/tejas-kale/rhythm/issues/1) and captures the decisions in [issue #40](https://github.com/tejas-kale/rhythm/issues/40). Canonical domain terms are defined in [GLOSSARY.md](GLOSSARY.md), and code and UI use those terms consistently.

## 1. Scope

### In v2

Rhythm v2 strips the app down to five daily and weekly goals while keeping the existing app identity, sync, and backup pipeline.

- Eating rhythm: 2 to 3 Intakes per day and a 12 to 14 hour overnight Fasting Window.
- Portions: quick Portion Ratings against a standing Portion Rule, with an optional short note.
- Urges: standalone Urge logging with a note on what was craved, intensity from 1 to 5, trigger, outcome, and an optional linked Intake.
- Day Checks: three independent checks per calendar day shown side by side with no combined verdict.
- Weekly Movement: 3 Home Workouts and 2 Brisk Walks per Monday to Sunday week, read from Apple Health with manual ticks as fallback.
- Computed Weekly Review: summary of each Monday to Sunday week's numbers and urge patterns, calculated when opened.
- Reminders: one optional evening Nudge that fires only when nothing has been logged that day.
- Targets and settings: all Targets are editable in Settings and take effect from that day onward.
- Identity and data safety: the bundle ID, private CloudKit container, `sqlite-data` sync, store location, and automatic dated backups stay in place. Old v1 data is exported once before old tables are removed.
- Platform scope: new v2 screens are built for iPhone. The Mac target keeps compiling against the shared packages but gets no new screens yet.

### Out of scope

- Mac screens for v2 features (the Mac target only needs to keep compiling).
- An Apple Watch app.
- On-device or cloud LLM analysis, MLX, Hugging Face tokens, model downloads, and photo logging.
- Calorie, macro, or gram counting.
- Converting old v1 Intakes into the v2 schema.
- Notifications other than the single evening Nudge, including alerts when a fast target is reached.
- Written reflections or week-over-week comparisons in the Weekly Review.
- Step totals and workout types other than Home Workout and Brisk Walk.
- Plant diversity, fermented food, weight, waist, and State of Mind tracking.
- Streaks, badges, or any overall daily score.
- In-app restore or import.

## 2. Eating rhythm, portions and urges

### Logging an Intake

Logging an Intake is designed to take two taps so it stays fast enough for daily use. The user taps "Log eating", confirms or edits the timestamp, picks a Portion Rating, and saves.

- Timestamp defaults to now and can be edited to log earlier eating or backfill a past day.
- Portion Rating is chosen with one tap from "smaller than planned", "as planned", or "larger than planned". The standing Portion Rule appears next to the rating buttons so every rating uses the same reference.
- A short note about what was eaten is optional, and saving without a note is always allowed.
- Under the clean fast rule, water, black coffee, and plain tea are never logged and do not count as eating or break a fast. Every other food or drink with calories, including a latte or a handful of nuts, counts as an Intake.
- Saved Intakes can be edited (time, Portion Rating, and note) or deleted. Editing, deleting, or backfilling an Intake recalculates affected Fasting Windows and Day Checks.

### Logging an Urge

Logging an Urge records a craving as its own event while it happens or after the fact.

- The user taps "Log urge", and the timestamp defaults to now with an option to edit it.
- Fields are a short note on what was craved, an intensity from 1 to 5, a trigger (`bored`, `stressed`, `tired`, `hungry`, `social`, or `saw food`), and an outcome (`rode it out`, `ate something`, or `swapped it`).
- When the outcome is `ate something`, the app offers to log a linked Intake with one tap. The linked Intake uses the Urge's timestamp and asks only for a Portion Rating, and the user can decline it.
- Saved Urges can be edited or deleted. Deleting an Urge leaves any linked Intake in place so eating records are not lost by accident.

## 3. Fasting Window and Day Checks

### Fasting Window

The Fasting Window is computed automatically from Intake timestamps, so the user never starts or stops a timer.

- Measured from the last Intake of one day to the first Intake of the next day, and counted toward the calendar day the fast ends.
- Default Targets are 12 hours to pass and 14 hours as the stretch goal.
- Carries over the existing 18-hour cap and "Missing dinner?" backfill cue when a fast appears unusually long.
- The Today screen shows how many hours have elapsed since the last Intake.

### Day Checks

Each calendar day shows three independent Day Checks side by side with no overall daily verdict, so one slip does not hide the goals that went well. A day with no Intakes logged is shown as unlogged rather than as a pass or a fail.

- Intake count: judged against the daily range in Targets (default 2 to 3). Reports `unlogged` at 0, `under` at 1, `pass` at 2 or 3, and `over` at 4 or more.
- Fasting Window: `pass` when the fast ending that day reaches the pass target (default 12 hours), `fail` when it is shorter, and `unlogged` when no fast ended that day.
- Portion Ratings: `pass` when every Intake on that day is rated "smaller than planned" or "as planned", `fail` when any Intake is rated "larger than planned", and `unlogged` when no Intakes are logged.

## 4. Weekly Movement

Movement tracks two activity kinds across a Monday to Sunday week against weekly Targets (default 3 Home Workouts and 2 Brisk Walks).

- Home Workout: Apple Health workouts of type strength, functional strength, HIIT, core training, yoga, or Pilates lasting 15 minutes or more. Workout location is not checked.
- Brisk Walk: Apple Health walking workouts lasting 30 minutes or more. Pace is not checked.
- Step totals and all other workout types are ignored.
- Manual ticks: the user can tick off a Home Workout or Brisk Walk by hand for a day, and remove a manual tick to fix a mistake.
- Deduplication: a manual tick and a matching Apple Health workout of the same kind on the same day count once.
- Permission fallback: if Apple Health access is denied or unavailable, Movement works using manual ticks only.

## 5. Weekly Review

The Weekly Review covers a single Monday to Sunday week and is computed when opened rather than stored or generated by a model. Because the app calculates it from the underlying Intakes, Urges, Day Checks, and Movement, edits and backfills appear immediately. Any past week also stays available from its stored records.

Each Weekly Review shows:

- How many days passed each of the three Day Checks.
- The average number of Intakes per day.
- The Fasting Window length for each day of the week.
- Counts of Portion Ratings across "smaller than planned", "as planned", and "larger than planned".
- Home Workouts and Brisk Walks completed against the weekly Targets.
- Urge counts grouped by trigger and by hour of day.
- The share of Urges with outcome `rode it out`.

## 6. Reminders (Nudge)

Nudge is narrowed to a single optional local notification on iPhone.

- Scheduled at a configurable evening time, 21:00 by default.
- Fires only when no Intake has been logged that day, and stays silent once an Intake exists.
- Can be rescheduled or turned off in Settings. No other notifications are scheduled.

## 7. iPhone screens and setup

New UI screens live in `RhythmUI` and target iPhone. The Mac target keeps compiling with the shared code and receives no new screens in v2.

- Initial setup: asks for starting Targets with current defaults filled in, prompts for a Portion Rule (such as "one normal plate, no seconds"), and requests Apple Health workout access.
- Today screen: opens with the hours since the last Intake, followed by large "Log eating" and "Log urge" buttons, today's Intake count, this week's Movement tally, and a link to today's list of Intakes and Urges.
- Logging sheets: the "Log eating" sheet for Intakes and the "Log urge" sheet for Urges, including the optional linked Intake step.
- Day list: shows a day's Intakes and Urges for inspection, editing, deletion, and backfilling.
- Weekly Review: week list and week detail views for current and past Monday to Sunday weeks.
- Settings: Targets, evening Nudge time and toggle, automatic backups, and manual data export.

## 8. Targets and settings

All Targets are synced via SQLite and CloudKit and stored with the calendar day they take effect. Changing a Target creates a new record starting from that day, so past days remain judged against the Targets that were in force on those days.

| Setting | Scope | Default |
|---|---|---|
| Daily Intake range | Synced (Targets) | 2 to 3 |
| Fasting Window pass and stretch hours | Synced (Targets) | 12 hours pass, 14 hours stretch |
| Weekly Movement counts | Synced (Targets) | 3 Home Workouts, 2 Brisk Walks |
| Portion Rule | Synced (Targets) | User text set during setup |
| Evening Nudge time and toggle | Local (iPhone) | Enabled at 21:00 |
| Automatic dated backup folder and toggle | Local (Mac) | Off until folder chosen |

## 9. Architecture, schema and migration

### Modules

`HealthStore` in `RhythmCore` remains the single public interface to the domain and the main test seam.

- `HealthStore` exposes save, update, delete, and fetch for Intake and Urge (including creating an Urge with a linked Intake in one call), save and delete for manual Movement ticks, read and save for Targets with effective dates, Day Checks for a date range as of a given time, hours since the last Intake as of a given time, the weekly Movement tally, the computed Weekly Review, and live update variants of day and week queries for the UI.
- Adherence calculation reworks the existing module to keep the Fasting Window calculation (including its 18-hour cap and backfill cue) and replace Phase-gated Habit states with the three Day Checks judged against the Targets in effect each day.
- Movement matching reworks the existing Apple Health import to classify workouts into Home Workout or Brisk Walk by activity type and minimum duration, drop step totals and other workout types, and deduplicate same-day manual ticks against Health workouts.
- Weekly Review replaces the model-prompt builder with a pure calculation over the week's Intakes, Urges, Day Checks, and Movement.
- Nudge reduces the scheduler to the single conditional evening reminder.

Removed modules and features include `RhythmInference` and the MLX dependency, model download and Hugging Face token handling, photo attachments, intake enrichment and analysis, plant catalog and diversity, Saved Dish, Dietary Profile, Program and Phase progression, Daily Check-In, State of Mind, Body Measurements, Weight Trend, and their screens and tests.

### Schema

New tables are defined for Intake (reshaped), Urge, manual Movement tick, and Targets. Every table follows the existing CloudKit and `sqlite-data` rules, using UUID primary keys, no non-primary-key `UNIQUE` constraints, and optional or defaulted columns where sync requires them.

- Urge references its optional linked Intake by Intake ID, and deleting the Urge leaves the Intake untouched.
- Urge trigger and outcome are stored as fixed string values (`bored`, `stressed`, `tired`, `hungry`, `social`, `saw food`, and `rode it out`, `ate something`, `swapped it`).

### Migration and data safety

Bundle ID (`com.tejaskale.healthtracker`), CloudKit container (`iCloud.com.tejaskale.healthtracker`), store location, backup naming (`rhythm-YYYY-MM-DD.sqlite`), and manual SQLite export stay unchanged.

First, on the first launch of v2 against an existing v1 store, the app writes one final export of the old store in the existing export format next to the automatic backups. Second, only after the export succeeds, the app drops the old tables and creates the new v2 tables without converting old Intakes into v2 Intakes. Third, if the export fails, the app stops the migration, keeps the old data intact, and shows an error.

## 10. Testing

Store tests drive `HealthStore`'s public API against a temporary SQLite file using a fixed calendar and explicit "as of" times. Tests check only the values returned by the public API and do not reach into database tables or private helpers.

- Intake save, edit, delete, and backfill, and their effect on Day Checks and Fasting Windows.
- Fasting Window across midnight, counted toward the day it ends, with 12-hour pass and 14-hour stretch.
- Intake count Day Check (`unlogged` at 0, `under` at 1, `pass` at 2 or 3, `over` at 4 or more) and Portion Rating Day Check (fails on any "larger than planned").
- Targets with effective dates, confirming past days use the Targets in force on those days.
- Urge save with and without a linked Intake, and Urge deletion keeping the linked Intake.
- Movement classification by type and minimum duration, manual ticks, same-day deduplication, and Monday to Sunday tally.
- Every number in the Weekly Review for a sample week.
- Evening Nudge decision: fires when the day has no Intake, stays silent when an Intake exists, and stays silent when turned off.
- Migration: export written before old tables are dropped, and old data kept intact if the export fails.
- One iPhone UI smoke test: log an Intake, log an Urge with "ate something" and accept the linked Intake, and verify the Today screen shows the updated Intake count.

## 11. Planning record

- v2 spec issue: [Rhythm v2: strip down to eating rhythm, urges and weekly movement](https://github.com/tejas-kale/rhythm/issues/40)
- Domain glossary: [GLOSSARY.md](GLOSSARY.md)
- Superseded v1 planning map: [Health Tracker v1 Spec](https://github.com/tejas-kale/rhythm/issues/1)
