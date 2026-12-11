# Pet Tracker

A calm, warm, **local-first** Flutter mobile app for tracking pet care tasks, timelines, health records, and costs — styled with a unified Light/Dark Liquid Glass design language.

## Documentation
- [Project Plan](docs/project_plan.md) — product scope, current MVP status, user flow, services, release checklist, and risks.
- [App Screens and Backend Design](docs/design.md) — full 19-screen specification and Rust/Axum + MySQL backend architecture.
- [Build Roadmap](docs/roadmap.md) — phased checklist tracking completed Phase 1 core vs upcoming Phase 2 & 3 work.

## Project Structure

```text
Pet-Tracker/
├── docs/
│   ├── design.md          # Complete screen + backend specification
│   ├── project_plan.md    # Product plan, status, release process, and risks
│   └── roadmap.md         # Phased implementation checklist
├── lib/
│   ├── main.dart          # App entrypoint (ProviderScope + Firebase initialization)
│   ├── app/               # MaterialApp.router, auth-gated routes, and 4-tab swipeable AppShell
│   ├── core/
│   │   ├── auth/          # Google Sign-In, Firebase Email Auth + verification, link/unlink & data claim
│   │   ├── l10n/          # English & Thai (ไทย) localization strings
│   │   ├── notifications/ # Local reminder planner & flutter_local_notifications wrapper
│   │   ├── theme/         # Unified Light/Dark fonts & persisted preferences (lang, theme, units, week start)
│   │   └── widgets/       # LiquidGlassNavBar, GlassSurface, AmbientBackground, BreedPickerField, PetAvatarArt
│   ├── data/
│   │   └── local/         # Drift SQLite tables, AppDatabase, pet ordering, and Riverpod providers
│   ├── domain/            # Pure domain rules (meal slots, presets, species breeds, reminder schedule projection)
│   └── features/          # Active screens & modal sheets
│       ├── auth/          # Forced sign-in/register, email verification polling, and Account management
│       ├── costs/         # Monthly & lifetime spending + expense feed
│       ├── events/        # 2-tap Add Event sheet, More Types search, 1-photo upload & Add/Edit forms
│       ├── pets/          # Create Pet (type-to-find breed, birthday/adoption dates), reorderable Pets list, Profile
│       ├── reminders/     # Repeating calendar (Sun/Mon week start), detail/edit & Add Reminder sheet
│       ├── settings/      # Compact Language, Sun/Moon/System Appearance, kg/lb Units & Week Start
│       ├── timeline/      # Important feed default, Daily calendar heatmap (Meals/Water/Snacks) & Weight graph
│       └── today/         # Pet carousel, swipeable date-capped 3×2 care card, Weight sheet & clickable reminders
├── web/                   # Chrome web runner + Drift SQLite WASM (`sqlite3.wasm`, `drift_worker.js`)
└── test/                  # Domain, auth provider, notification, Drift DB, and UI requirement widget tests
```

## Getting Started

```bash
flutter pub get
flutter test
flutter analyze
flutter run -d chrome --web-port=8080
```

> **Tip for Chrome:** Using `--web-port=8080` keeps `localhost:8080` as a fixed origin so your saved pets, logs, and settings persist in browser storage across restarts (otherwise Flutter assigns a random port each time).
