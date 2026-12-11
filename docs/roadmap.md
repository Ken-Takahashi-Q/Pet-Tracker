# Build Roadmap

This project follows a **local-first** architecture: the Flutter app works offline with a local SQLite database from day one, and syncs to a Rust/Axum backend once multi-user households and cloud backup are added.

## Phase 1 — Local-First Core (Flutter)

Goal: get to a usable daily pet care app offline without waiting for a backend.

- [x] **Local DB & Providers:** Drift SQLite (`Households`, `Pets`, `Events`, `Reminders`) with UUID PKs, soft deletes (`deletedAt`), persistent `petOrderProvider`, Riverpod streams, and Drift Web WASM support (`web/sqlite3.wasm`, `web/drift_worker.js`).
- [x] **Gaussian Frosted Glass UI & Global Preferences:** Smooth `BackdropGroup` / `BackdropFilter.grouped` + `RepaintBoundary` rendering across Light & Dark modes, blurred floating bottom `LiquidGlassNavBar` (centered `+` icon), swipeable 4-tab `PageView`, unified EN/TH fonts, inline field error validation, and compact single-line Settings for **Language (EN / ไทย)**, **Appearance (System / Sun / Moon)**, **Units (`kg` / `lb`)**, and **Week Start (`Sun` / `Mon`, default `Sun`)**.
- [x] **Forced Auth (Google + Verified Email):** Centered 2-step sign-in (`Google Sign-In` + Firebase Auth Email registration/sign-in on `pet-tracker-hb-2026`) with automatic email verification link polling, post-login Google account linking (`linkGoogleAccount` migrates local data safely), and **Unlink Google account** restoring linked Email sessions or preserving local records.
- [x] **Create Pet & Pets List (Screens 2, 8):** Species selector, searchable type-to-find `BreedPickerField`, linked birthday & adoption date boxes (no approximate-age/schedule toggle on creation), drag-to-reorder `PetsScreen` synced with Today carousel, and an `"Add pet"` button positioned under the last pet.
- [x] **Today Quick Care & Reminders (Screens 3, 7):** Pet carousel, nested swipeable `PageView` 3×2 care card for backdating logs up to the pet's adoption date (with clickable date picker jump), clickable **Coming up** reminder rows opening `showReminderDetailSheet` for viewing/editing, swipe-to-snooze/skip, and a repeating `RemindersScreen` calendar (`reminderOccursOnDay` / `advanceReminderDate`) obeying `weekStartProvider`.
- [x] **Timeline & Add/Edit Event (Screens 4–6):** **Important**-first default view (search removed), dedicated **Daily** calendar heatmap (`Meals` / `Water` / `Snacks`), **Weight** line chart (`_WeightChartPainter`), category chips, 2-tap Add Event with Material icons & compact More grid, 1-photo event upload (auto-resized `1280px` max, `2 MB` cap; multi-photo planned for Pro), and Event Detail + Edit/Delete.
- [x] **Pet Profile & Edit Pet (Screen 9):** Overview, Health, Records, and Costs tabs + full Edit/Delete sheet.
- [x] **Local Push Notifications:** Wired `flutter_local_notifications` + `timezone` with Android 13+ permission, exact alarms, boot receiver, and a 50-item rolling window refreshed on app resume for iOS.
- [x] **Pet Photos:** Gallery photo picker (`image_picker`) in Create Pet and Edit Pet backed by `Pets.photoRef` with vector avatar fallback.
- [x] **App ID & CI:** Set `work.highbridge.pettracker` on Android and iOS (removed `share_plus` to avoid KGP warning), and configured `.github/workflows/ci.yml` (`flutter analyze` + 45 unit/DB/widget tests).

## Phase 2 — Insights, Records & Export (Flutter)

Goal: turn logged events into long-term value for pet owners and vets.

- [x] **Enhanced Health Insights (Screen 10):** Date range filters (`3M`, `1Y`, `All`), species & size healthy-range band, interactive chart points, and 10%/30-day weight change alerts across Timeline Weight and Pet Profile Health tabs.
- [ ] **Costs Dashboard (Screen 11):** 12-month bar chart, category breakdown, and budget alerts (monthly & lifetime totals + expense feed already live).
- [ ] **Memories & Milestones (Screen 12):** On-this-day cards and shareable on-device image cards.
- [ ] **Vet Summary & Pet Passport (Screen 13):** PDF generation & system share sheet (`pdf` + `printing`), and Pro multi-photo event attachments.
- [ ] **Data Export UI (Screen 19):** Backend JSON serializer (`exportAllDataAsJson`) is kept in `AppDatabase`; Export Data Settings tile was temporarily removed alongside `share_plus` until Phase 2/3 export/account deletion launches.

## Phase 3 — Backend & Multi-User Sync (Sibling `../backend` Cargo workspace)

Goal: accounts, shared households, sync, media backup, and subscriptions.

**Follow the Part 2.13 build order in `docs/design.md`:**
1. Cargo workspace (`api`, `service`, `repo`, `adapters`, `worker`, `common`), config, health probes, sqlx migrations, Docker Compose (MySQL + Redis).
2. Auth (Apple & Google ID token verification, JWT + rotating refresh tokens), devices, `GET /v1/me`.
3. Households, memberships, and centralized Axum authorization extractor.
4. Invites with transactional redeem + Redis rate limiting.
5. Sync `GET/POST /v1/households/{id}/changes` (pull by `seq`, push with last-write-wins by `updated_at`).
6. RevenueCat webhooks and owner-based household entitlements.
7. S3-compatible presigned media uploads & short-lived signed downloads.
8. Outbox worker, FCM push notifications, and soft-delete cleanup jobs.
9. Account deletion (`DELETE /v1/me`) and server-side export (`GET /v1/me/export`).
10. Load test sync, security review, and production deploy.

**Wire Flutter Screens 14–16 & 18:**
- Household management, invite codes/QR, Join screen, Sign in with Apple/Google, and contextual Paywall.
