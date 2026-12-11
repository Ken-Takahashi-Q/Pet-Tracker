# Build Roadmap

This project follows a **local-first** architecture: the Flutter app works offline with a local SQLite database from day one, and syncs to a Rust/Axum backend once multi-user households and cloud backup are added.

## Phase 1 — Local-First Core (Flutter)

Goal: get to a usable daily pet care app offline without waiting for a backend.

- [x] **Local DB & Providers:** Drift SQLite (`Households`, `Pets`, `Events`, `Reminders`) with UUID PKs, soft deletes (`deletedAt`), Riverpod streams, and Drift Web WASM support (`web/sqlite3.wasm`, `web/drift_worker.js`).
- [x] **Liquid Glass UI & Preferences:** Light/Dark Liquid Glass design system, floating bottom-center `LiquidGlassNavBar`, vector `PetAvatarArt`, and `shared_preferences` persistence for **Language (EN / ไทย)**, **Appearance (System / Light / Dark)**, and **Weight units (`kg` / `lb`)**.
- [x] **Create Pet & Pets List (Screens 2, 8):** Species selector, birthday/approx age, size class, suggested reminders, celebration modal, and active pets list.
- [x] **Today Quick Care & Reminders (Screens 3, 7):** Pet carousel, 3×2 care grid (**Breakfast / Lunch / Dinner** tick toggles, **Snack `+1`/`−`**, **Drink water `+1`/`−`**, **Weight**), Reminders calendar view, Add Reminder sheet, and swipe-to-snooze/skip.
- [x] **Timeline & Add/Edit Event (Screens 4–6):** Monthly chronological feed, search + 5-category filters, milestone hero card, 2-tap Add Event sheet + More Types search, Event Detail + Edit & soft-delete.
- [x] **Pet Profile & Edit Pet (Screen 9):** Overview, Health, Records, and Costs tabs + full Edit/Delete sheet.
- [ ] **Local Push Notifications:** Wire `flutter_local_notifications` + `timezone` so scheduled reminders fire on device.
- [ ] **Pet Photos:** Real photo selection from camera/library (`image_picker` / `photo_manager`).

## Phase 2 — Insights, Records & Export (Flutter)

Goal: turn logged events into long-term value for pet owners and vets.

- [ ] **Weight & Health Charts (Screen 10):** `fl_chart` line chart with date range filters, species healthy-range band, and 10%/30-day weight change alert.
- [ ] **Costs Dashboard (Screen 11):** 12-month bar chart, category breakdown, and budget alerts (monthly & lifetime totals + expense feed already live).
- [ ] **Memories & Milestones (Screen 12):** On-this-day cards and shareable on-device image cards.
- [ ] **Vet Summary & Pet Passport (Screen 13):** PDF generation & system share sheet (`pdf` + `printing`).
- [ ] **Data Export (Screen 19):** Free JSON and CSV export of all local data.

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
