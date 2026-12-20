# Fieldbook (`field_visits`)

Offline-first Flutter app for logging daily shop visits. Visits are persisted immediately to SQLite on the device and synced in the background with idempotency keys so retries are safe.

## Features

- Log a shop visit with shop name, outcome (`Completed`, `Follow-up`, `Shop closed`), and note.
- Local-first persistence with `sqflite` (`fieldbook.db`), storing today's visits and pending sync state across restarts.
- Automatic background sync on launch, save, app resume, and every 20 seconds (`VisitController`).
- Manual **Retry** action when visits remain pending or fail to send.
- Idempotent stub server (`LocalVisitEndpoint`) backed by `stub_receipts` keyed by visit ID.

## Project Structure

- [lib/main.dart](lib/main.dart) — App entrypoint and `FieldbookApp` lifecycle wrapper (opens/closes SQLite, triggers sync on resume).
- [lib/theme.dart](lib/theme.dart) — Colors, `buildFieldbookTheme()`, and shared layout primitives (`PageWidth`, `ActionBar`, `StatusPill`, `FieldLabel`).
- [lib/visits_page.dart](lib/visits_page.dart) — `VisitsPage` with a lazy `CustomScrollView` + `SliverList.builder`, `DayPanel`, `SyncStrip`, and `VisitCard`.
- [lib/log_visit_page.dart](lib/log_visit_page.dart) — `LogVisitPage` form with validation and save guard.
- [lib/visits.dart](lib/visits.dart) — Domain model (`Visit`, `VisitOutcome`), `SqliteVisitStore`, `LocalVisitEndpoint`, and `VisitController` (with injectable clock for deterministic date testing).
- [test/visits_test.dart](test/visits_test.dart) — Unit and SQLite persistence tests.
- [test/flow_test.dart](test/flow_test.dart) — Widget flow tests covering logging, validation, sync retry, clock rendering, and lazy scrolling.

## Running

```bash
flutter pub get
flutter run
```

To simulate sync failures and exercise the pending/retry flow:

```bash
flutter run --dart-define=FAIL_SYNC=true
```

## Testing & Analysis

```bash
flutter analyze
flutter test
```

## One Thing I'd Change

Replace the fixed 20-second periodic sync timer in `VisitController` with connectivity-aware triggering plus exponential backoff (and jitter). That avoids unnecessary wakeups/retries while completely offline and syncs faster the moment signal returns.

## What I'd Do Next

- Swap `LocalVisitEndpoint` for a real HTTP client using the visit `id` as an idempotency key header, keeping the existing retry semantics.
- Add optional shop-front photo capture stored on disk with its local path in SQLite, uploaded separately after the visit record syncs.
- Add a history view for previous days and editing/deleting pending visits.
- Align the platform display names (`android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist`) with `Fieldbook`.
- Add a short screen recording linked from this README demonstrating offline logging, restart persistence, and retry sync.
