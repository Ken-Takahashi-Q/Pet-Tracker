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
│   ├── main.dart          # App entrypoint (ProviderScope)
│   ├── app/               # MaterialApp.router, routes, and 4-tab AppShell
│   ├── core/
│   │   ├── l10n/          # English & Thai (ไทย) localization strings
│   │   ├── theme/         # Warm Light/Dark Liquid Glass tokens & persisted preferences
│   │   └── widgets/       # LiquidGlassNavBar, GlassSurface, AmbientBackground, PetAvatarArt
│   ├── data/
│   │   └── local/         # Drift SQLite tables, AppDatabase, and Riverpod providers
│   ├── domain/            # Pure domain rules (meal slots, searchable event presets)
│   └── features/          # Active screens & modal sheets
│       ├── costs/         # Monthly & lifetime spending + expense feed
│       ├── events/        # 2-tap Add Event sheet, More Types search, and Add/Edit forms
│       ├── pets/          # Create Pet + celebration, Pets list, Pet Profile, Edit Pet
│       ├── reminders/     # Calendar view and Add Reminder sheet
│       ├── settings/      # Persisted Language (EN/TH), Appearance, and Weight Units
│       ├── timeline/      # Story feed, search/category filters, and Event Detail
│       └── today/         # Pet carousel, 3×2 care grid, Weight sheet, swipeable reminders
├── web/                   # Chrome web runner + Drift SQLite WASM (`sqlite3.wasm`, `drift_worker.js`)
└── test/                  # Domain, localization, and in-memory Drift database tests
```

## Getting Started

```bash
flutter pub get
flutter run -d chrome --web-port=8080
```

> **Tip for Chrome:** Using `--web-port=8080` keeps `localhost:8080` as a fixed origin so your saved pets, logs, and settings persist in browser storage across restarts (otherwise Flutter assigns a random port each time).
