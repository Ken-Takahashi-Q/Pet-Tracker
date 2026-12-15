# Pet Care Timeline App: Project Plan

Working title: *Pet Care Timeline App* (final name to be decided)
Owner: Ken
Status: Phase 1 Local-First MVP in progress (`/Users/ken/Code/Pet-Tracker`)

## Handoff & Current Status (as of 11 Dec 2026)

The local-first Flutter app is actively built in `/Users/ken/Code/Pet-Tracker` (with desktop folders `linux/`, `macos/`, and `windows/` removed; `android/`, `ios/`, and `web/` kept).

### Status

- Design canvas with core screens (Today, Timeline, Add event, Create pet, More types): https://claude.ai/artifact/NESrCEPWvd1tzbAbnfxJVQ
- Full screen specs and backend design (API, MySQL schema, sync, invites, build order): https://claude.ai/artifact/9PAA3WuUf2y73v2Jk6KtWd (mirrored in `docs/design.md`)
- **Implemented in `/Users/ken/Code/Pet-Tracker`:**
  - Drift SQLite (`Households`, `Pets`, `Events`, `Reminders`), Riverpod, `go_router` (auth-gated), `shared_preferences`, `flutter_localizations`, and Chrome Drift Web (`web/sqlite3.wasm` + `web/drift_worker.js`).
  - Firebase Auth (`pet-tracker-hb-2026`) + Google Sign-In (`google_sign_in`): forced first-launch sign-in/register screen supporting Email verification links and Google login, Account management for linking Google to an Email account (migrating local ownership via `claimLocalDataForUser`) and unlinking Google while keeping all local records intact.
  - Smooth Gaussian frosted glass (`BackdropGroup` + `BackdropFilter.grouped` + `RepaintBoundary`) across **Light & Dark** modes, blurred floating bottom `LiquidGlassNavBar`, swipeable 4-tab `PageView`, unified EN/TH typography, inline validation warnings, and compact single-line Settings (**EN / ไทย**, **System / Sun / Moon**, **kg / lb**, **Week start Sun / Mon**).
  - Screens built: **Today** (ordered pet carousel, swipeable date-capped `PageView` care card with clickable date picker, clickable upcoming reminders with detail/edit sheet, swipe-to-snooze/skip), **Timeline** (**Important** default without search, **Daily** calendar heatmap for Meals/Water/Snacks, **Weight** line graph, category filters, Event Detail + Edit/Delete), **Add Event** (Material icon tiles + compact More grid, 1-photo auto-resized upload capped at 2 MB), **Create Pet** (searchable breeds, linked birthday & adoption dates), **Pets List** (drag-to-reorder synced with Today + footer Add pet card), **Pet Profile** (Overview/Health/Records/Costs + Edit/Delete), **Reminders Calendar** (repeating schedule projection + Sun/Mon start + detail/edit), **Costs**, and **Settings** (Export Data UI temporarily removed along with `share_plus`).
- **Verification:** `flutter test` (**45/45 passing**) and `flutter analyze` (0 errors).
- GitHub repo created. Domain `highbridge.work` bought, with `admin@highbridge.work` as the account email.
- Apple Developer and Google Play are not enrolled yet. Decision: write code first and enroll in parallel.
- App name is undecided. Shortlist: Petkeep, CoPet, Petlog, Petwise. The name must be species-neutral and not paw-based.

### Decisions

- Stack: Flutter, Riverpod, Drift (SQLite), `go_router`, `shared_preferences`, Firebase Auth + Google Sign-In. Backend later: Rust (Axum, Tokio), MySQL, Redis, S3-compatible storage, FCM. Rust is not needed for app performance.
- **Forced Sign-In (Updated 11 Dec 2026):** Users sign in with Google or verified Email/Password before accessing the main app shell; all pet/event/reminder records continue saving locally to Drift and migrate cleanly when linking/unlinking Google.
- No AI features. Health tracking is rule-based (weight range, schedules).
- Photos stay on the device (free tier allows 1 auto-resized image per event up to 2 MB; Pro will unlock multi-photo uploads & cloud backup). Upload happens only for shared photos or paid backup.
- Households: a user can belong to 2, joined by invitation code or link. Premium follows the household owner (assumption, still open).
- **Effortless Today panel:** **3×2 quick grid** — **Breakfast / Lunch / Dinner** one-tap tick toggles (`✓`/`—`), **Snack (`+1`/`−`, merged with Treats)**, **Drink water (`+1`/`−`)**, and **Weight** (uses global `kg`/`lb`). Swiping left on the card (via nested `PageView`) or tapping its date label jumps to previous days capped at the pet's adoption date.
- **Calendar & Reminders:** Week starts on Sunday by default (`Sun` / `Mon` configurable in Settings), repeating reminders project future occurrences onto calendar grids, and upcoming reminder rows open a detail/edit sheet when tapped.
- Look: sage and cream background (or warm charcoal + ambient blobs in Dark mode), soft peach/coral accent, Gaussian frosted glass cards, blurred bottom navbar, and tilted pet cards with vector portraits.

### Event model

There are 18 event types in 5 categories. Category is derived in code, and presets (for example rabies, nail trim) are a `subtype` field, not new types. Cost is a field on any event, so Expense is only for costs with no other event. The Add sheet shows 7 types with Material icons plus compact More chips, and daily care stays off it.

| Category | Types |
| --- | --- |
| Daily care | Meal, Water, Walk, Treat, Potty |
| Health | Vaccine, Vet visit, Medication, Weight, Symptom, Grooming |
| Money | Expense |
| Memories | Milestone, Photo, Note, Trip |
| Records | Document, Renewal |

### User flow

1. First launch creates a local household silently and opens the forced Sign-In screen (language switcher in top-right, Google login, or Email register/sign-in with email verification activation).
2. Today shows ordered tilted pet cards, the swipeable & date-clickable Today care panel, and clickable Coming up reminders with detail/edit, one-tap complete, and swipe-to-snooze/skip.
3. There are three ways to log: a one-tap log on Today (for today or any past date since adoption), the center `+` button to the Add sheet + optional resized photo, or completing a reminder.
4. Timeline defaults to **Important** events (hiding routine water/meals/snacks and weights), while **Daily** visualizes meals/water/snacks in a calendar heatmap and **Weight** plots weight history in a chart.
5. Optional (Phase 3): Invite or join a household by code or link, cloud sync, multi-photo attachments, and server backup behind the paywall.

### Services

| Service | Used for | When | Status |
| --- | --- | --- | --- |
| GitHub | Code repo | Now | Done |
| Domain highbridge.work and admin email | Accounts, invite links, privacy page | Now | Done |
| Apple Developer | TestFlight, App Store, Sign in with Apple, purchases | Enroll in parallel | Not started |
| Google Play Console | Android release, closed test (about 12 testers for 14 days, verify current rule) | Soon | Not started |
| Firebase | Auth (`pet-tracker-hb-2026`), Crashlytics later, push (FCM) later | Auth live; Crashlytics/FCM before beta | In progress |
| Sentry (optional) | App and server errors | Before beta | Not started |
| RevenueCat | Purchases and subscriptions | Before the paywall | Not started |
| Apple tax and banking, Play merchant profile | Charging money | Before selling | Not started |
| Google OAuth client, Apple Services ID and key | Sign-in | When building accounts | Not started |
| Cloudflare (DNS, Pages, R2) | Website, privacy page, photo storage | With the backend | Not started |
| VPS hosting and uptime monitoring | Rust API | With the backend | Not started |
| Codemagic or GitHub Actions | Builds and store uploads | Before beta | Not started |

## 1. Overview

A mobile app that records a pet's whole life on one timeline and turns recurring care into reminders. Vaccines, vet visits, medication, weight, expenses, milestones, and photos all become events on a single feed. Households can share a pet's record with family members and sitters through invitation codes.

The core idea is that the calendar is only the input. The lasting value is a living record of the pet's life, which becomes more valuable every year and is the natural reason to pay for sync, backup, and sharing.

## 2. Goals and non-goals

### Goals

- Make it fast to add a pet and log care in under a minute.
- Never let a user miss a vaccine, medication, or recurring task.
- Give a clear picture of a pet's health history and lifetime cost.
- Support shared care so two people don't double-dose or forget.
- Work for any species, not only dogs and cats, and stay useful offline.

### Non-goals (for now)

- No AI features or medical advice.
- No diagnosis or dosing suggestions. The app records and reminds only.
- No video editor or collage features (an earlier idea, dropped as too niche).
- No marketplace, social network, or pet GPS tracking.
- No requirement to upload photos to our servers.

## 3. Target users

- Pet owners who manage vaccines, preventives, and vet visits and want one reliable place for them.
- Households where more than one person cares for the pet.
- Adult children tracking care for a parent's pet, which is why a user can belong to two households.
- Owners of non-dog and non-cat pets (rabbits, birds, reptiles, fish) who are underserved by apps built around dogs and cats.

## 4. Product principles

1. **Timeline first.** Everything is an event on one feed. Reminders, expenses, and weight charts are views of the same data.
2. **Local-first.** The app works fully offline and without an account. Sync and sharing are optional upgrades.
3. **Records, not advice.** Rule-based schedules and ranges only, always with a "consult your vet" note.
4. **Privacy by default.** Photos stay on the device. Only what is needed for sharing and backup reaches the server.
5. **Species-neutral.** Naming, copy, and presets must not assume a dog or cat.

## 5. Feature scope

### 5.1 Pet profiles

- Multiple pets per household, any species
- Name, species, breed, birth or adoption date, photo, microchip number, allergies, vet contact, insurance policy
- A shareable "pet passport" page with everything a sitter or vet needs

### 5.2 Timeline

- One chronological feed per pet and one combined feed per household
- Event types: vaccine, vet visit, weight, medication, meal change, expense, photo, milestone, note
- Auto events: birthday, adoption anniversary, "day 1,000 together"
- Quick-add chips for milestones such as "first snow" or "learned to sit"
- "On this day" memories pulled from past events and linked photos

### 5.3 Reminders and tasks

- Suggested schedules by species and age (vaccines, preventives, deworming, grooming, checkups)
- Repeating tasks with done, skipped, and snoozed states
- Repeat-until-done mode for medication
- Lead-time reminders (for example, one week before)
- Shared completion: who completed a task and when
- Low-stock estimate for food based on bag size and daily portion

### 5.4 Health tracking (rule-based)

- Weight log with chart and a healthy-range band by size class
- Simple threshold alerts (for example, weight change over 10% in 30 days)
- Life-stage label (young, adult, senior) that adjusts the checklist
- Medication courses with start date, end date, and doses given
- Vet visits with reason, cost, notes, and next visit date
- Vet-ready PDF summary

### 5.5 Expenses

- Expenses recorded as events with an amount and category (food, vet, grooming, insurance, toys, boarding)
- Totals per pet, per month, and lifetime
- Receipt attachment, with optional OCR later
- Insurance claim tracking (later)

### 5.6 Households and sharing

- A user can belong to up to two households (a configurable limit) and can own up to two of them; free accounts are limited to two homes in total (owned plus joined)
- Join through an invitation code or link
- Roles: owner, member, viewer
- Owner can revoke invitations and remove members
- Events show who created them

### 5.7 Photos

- Photos stay in the user's own library; the app stores a reference and a small thumbnail
- Link a photo album to a pet to build the timeline automatically
- Uploading to our servers happens only for shared photos and optional cloud backup, as a paid feature

## 6. Architecture

### 6.1 Mobile app

| Need | Choice |
| --- | --- |
| Framework | Flutter |
| State management | Riverpod |
| Local database | Drift (SQLite) |
| Navigation | go\_router |
| Preferences | shared\_preferences (theme, language EN/TH, kg/lb) |
| Notifications | flutter\_local\_notifications with the timezone package |
| Charts | fl\_chart |
| Photos | photo\_manager |
| PDF export | pdf and printing |
| Purchases | RevenueCat |
| Auth | Sign in with Apple and Google Sign-In |
| Deep links | app\_links |
| Crash reporting | Firebase Crashlytics or Sentry |

### 6.2 Backend (added after the MVP)

| Need | Choice |
| --- | --- |
| Server | Rust with Axum and Tokio |
| Database | MySQL (Postgres is an acceptable alternative) |
| Cache and rate limits | Redis |
| Object storage | S3-compatible (for example Cloudflare R2) |
| Auth | JWT access and refresh tokens, with Apple and Google ID token verification |
| Push notifications | FCM |
| API contract | OpenAPI via utoipa, with a generated Flutter client |
| Observability | tracing crate and Sentry |

### 6.3 Delivery tooling

- GitHub Actions for Rust tests, linting, and deployment
- Fastlane or Codemagic for iOS and Android builds and store uploads
- Separate staging and production environments

## 7. Data model

Everything belongs to a household, never directly to a user.

```
users         id, email or apple_id, display_name, created_at
households    id, name, created_by, created_at
memberships   user_id, household_id, role, joined_at
invites       code, household_id, role, expires_at, max_uses, used_count, created_by
pets          id, household_id, name, species, breed, birth_date, ...
events        id, pet_id, household_id, type, date, value, amount, note,
              media_ref, created_by, updated_at, deleted_at
reminders     id, pet_id, household_id, rule, next_due, status, ...
```

Rules:

- Event and record IDs are UUIDs generated on the client.
- Every synced row has `updated_at` and `deleted_at` (soft delete).
- The active household is a client-side choice, and every API call carries a household ID.
- One authorization check (middleware or extractor) verifies membership and role on every request.
- The local database includes `household_id`, `created_by`, `updated_at`, and `deleted_at` from day one, even before the backend exists. A local household is created silently on first launch.

## 8. Household invitations

- Codes are 6 to 8 characters, with ambiguous characters removed (no 0, O, 1, I, l).
- Codes expire (for example, after 48 hours) and have a use limit.
- Join attempts are rate-limited per user and per IP in Redis.
- Owners can revoke codes and remove members.
- Share links open the app through universal links and app links, with manual code entry as a fallback.
- Open decision: what happens to a household when its owner leaves or deletes their account (transfer ownership or delete the household).

## 9. Sync

- Phase 1 has no sync; the app is local-only.
- Phase 2: the client keeps `last_synced_at` per household, calls `GET /sync?since=` to pull changes, and `POST /sync` to push changed rows.
- Conflict rule: last write wins per row.
- Deletions propagate through `deleted_at`.

## 10. Notifications

- All reminders are local notifications so they work offline.
- Test early on real Android devices, because battery optimization can suppress notifications.
- Reminder-schedule logic is written as plain Dart functions with unit tests, since a wrong date is a trust-breaking bug.
- Server push through FCM is added later for shared-household events (for example, "Anna gave the heartworm pill").

## 11. Monetization

| Free | Paid |
| --- | --- |
| One pet, basic reminders, local timeline | Unlimited pets |
| Manual entries and weight chart | Household sharing and multi-device sync |
|  | Cloud backup of records and photos |
|  | Document storage with OCR |
|  | Vet-ready PDF, year in review, memory books |
|  | Widgets and themes |

Notes:

- Sync, sharing, and backup cost server money and protect something irreplaceable, which makes them the natural paywall.
- Offer a yearly plan alongside a one-time lifetime purchase, since many users dislike subscriptions.
- Pricing will be tested; initial ranges are roughly $20 to $30 per year or $40 to $60 lifetime.
- Secondary income, later: affiliate links and partnerships. These stay secondary to the core product.

## 12. Privacy, safety, and legal

- Privacy policy page and App Privacy answers are required on both stores.
- Minimize collected data; do not store photos on the server unless the user shares or backs them up.
- Health content is limited to user-entered records, reminders, and generic ranges, with a clear "consult your vet" note. No dosing advice.
- Vaccine and preventive schedule data must be accurate and reviewable; consider having a veterinarian review the presets.
- Plan for account and household deletion, and data export.
- Check trademark availability for the final name before launch.

## 13. Release process

### iOS

1. Mac with Xcode, and an Apple Developer account ($99 per year)
2. App ID, certificates, and provisioning profiles (automatic signing)
3. Archive and upload to App Store Connect
4. Test with TestFlight
5. Complete the listing: screenshots, description, privacy policy URL, App Privacy labels, age rating
6. Submit for review (usually 1 to 2 days; first-time rejections are common)

### Android

1. Google Play Console account ($25 one time)
2. Signed Android App Bundle with Play App Signing
3. Internal testing track first
4. New personal accounts may require a closed test with about 12 testers for 14 days before production access (verify current rules)
5. Complete the Data Safety form, content rating, and listing, then submit

### Accounts to prepare

- A dedicated admin email, ideally on the project's own domain, with support and privacy addresses forwarded to it
- A new Apple ID used only for development
- Domain with auto-renew and 2FA, needed for invite links and the privacy policy page
- Firebase project, RevenueCat account, and a password manager for recovery codes

## 14. Roadmap

### Phase 0: setup (week 0)

- Decide the final name and check stores, domain, handles, and trademark
- Buy the domain, create the admin email, and register developer accounts
- Create the monorepo with `app/`, `server/`, and `docs/`
- Start the Play closed-test clock early if required

### Phase 1: local MVP (weeks 1 to 6)

- **Done:** Flutter project, Drift schema, Today 3×2 quick care + carousel, Create Pet + celebration, Pets list + Pet Profile + Edit Pet, Timeline + search/category filters + Event Detail/Edit/Delete, Add Event + More Types, Reminders Calendar + Add Reminder + swipe-to-snooze/skip, Costs list, persisted Light/Dark, EN/TH, and `kg`/`lb` Settings.
- **Remaining:** `flutter_local_notifications` scheduling, real device photo picker (`image_picker` / `photo_manager`), weight chart with range band & 12-month costs chart (`fl_chart`), Vet summary & Pet passport PDF export, JSON/CSV data export, crash reporting, privacy policy, and beta testing.

### Phase 2: backend, sync, and sharing

- Rust API with accounts, households, invitations, and sync
- Shared completion and push for household events
- RevenueCat paywall for sharing, sync, and backup

### Phase 3: growth features

- Document OCR, year in review, memory books
- More species presets, widgets, and themes
- Optional insurance and expense extras

## 15. Validation plan

1. Ask pet owners in local groups and online communities how they track vaccines and medication today.
2. Review competitor apps (pet health trackers, vaccine reminder apps) and read their 1-star and 3-star reviews for gaps.
3. Put up a simple landing page with a waitlist.
4. Give the first prototype to 5 to 10 pet owners and watch where they get stuck.
5. Use retention and completed reminders to decide whether Phase 2 is worth building.

## 16. Risks and mitigations

| Risk | Mitigation |
| --- | --- |
| A plain calendar is too weak to keep users | Position as a life timeline with memories and shared care, not just reminders |
| Reminders fail silently on Android | Test on real devices early; guide users through battery settings |
| Wrong vaccine schedule data | Review presets, label as guidance, link to "ask your vet" |
| Few users pay | Put sharing, sync, and backup behind the paywall; test pricing and a lifetime option |
| Photo links break when changing phones | Store thumbnails; offer optional cloud backup |
| Name or trademark collision | Check stores, domains, handles, and trademark before launch |
| Health-liability exposure | Records and reminders only; no dosing or diagnosis |
| Scope creep | Keep the MVP local-only and ship before building the backend |

## 17. Open decisions

- Final app name, bundle ID, and domain
- Whether the first release targets iOS only or both platforms
- Owner-leaves behavior for households
- Household limit per user (currently two) and whether it becomes a paid perk
- Individual or organization developer account
- Exact free-tier limits and pricing

## 18. Next steps

1. Finish installing Xcode/CocoaPods or Android Studio so you can run on a mobile simulator/device, or preview in Chrome via `flutter run -d chrome --web-port=8080`.
2. Wire `flutter_local_notifications` + `timezone` for scheduled local reminder alerts.
3. Add `fl_chart` for Weight & Costs charts, photo selection, PDF export, and free JSON/CSV export.
4. Enroll in Apple Developer and Google Play so approval and the closed-test clock run while coding.
5. Pick the app name and check stores, domain, handles, and trademark before creating store records.
6. Recruit 5 to 10 pet owners for the first beta, then build the Rust backend following `docs/design.md` Part 2.13.
