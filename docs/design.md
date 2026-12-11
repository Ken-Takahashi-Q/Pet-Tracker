# App Screens and Backend Design

Companion to the Pet Care Timeline App project plan. Part 1 specifies every screen. Part 2 is the full backend design. The app name is still undecided, so it is referred to as 'the app'.

# Part 1: Screen design

## 1.1 Design foundations

**Feel:** calm, warm, and trustworthy. This is a record people keep for years, so it should feel like a well-kept journal, not a dashboard.

**Visual language**

- Material 3 base in Flutter, with custom theme tokens. Light and dark mode.
- Warm neutral background, one accent color for primary actions, and a small per-pet color (assigned automatically) used on avatars, timeline dots, and chart lines.
- Rounded cards, generous spacing, large touch targets (48 dp minimum).
- Species-neutral icons and copy. Say 'pet', not 'dog'. Species only changes presets and artwork.
- Microcopy is friendly and short: 'All caught up' instead of 'No pending tasks'.

**Navigation**

- Bottom bar with four tabs: **Today**, **Timeline**, **Costs**, **Pets**.
- A persistent **+** button on Today, Timeline, and Costs opens the Add Event sheet.
- Top bar on every tab: household switcher on the left (shows the active household name), pet filter chips below it, and an avatar on the right that opens Settings.
- Deep links: invite links open the Join screen; notification taps open the relevant task or event.

**Global components**

- Pet filter chips: 'All pets' plus one chip per pet. The selection persists per tab.
- Event card: icon by type, title, pet avatar, date, optional value (weight or cost), and creator initials in shared households.
- Empty states: a small illustration, one sentence, and one primary button.
- Error and offline: the app is local-first, so offline is normal. Show a small 'Not synced yet' badge only when sync is enabled and pending.

## 1.2 Screen map

1. Welcome and onboarding
2. Add pet (wizard)
3. Today
4. Timeline
5. Add event (sheet and forms)
6. Event detail and edit
7. Reminders: calendar view, add and edit reminder, complete flow
8. Pets list
9. Pet profile (Overview, Health, Records, Costs)
10. Weight and health charts
11. Costs
12. Memories and milestones
13. Vet summary and pet passport
14. Household: members, invites, switcher
15. Join household
16. Sign in and account
17. Settings and notification help
18. Paywall
19. Export, backup, and delete data

## 1.3 Screen specifications

### 1. Welcome and onboarding

**Purpose:** get to the first saved pet in under a minute.

- Screen A: one headline ('Your pet's whole life, in one place'), three short value lines (never miss a care task, keep every record, share care with family), and a **Get started** button. A small 'I have an invite code' link goes to Join.
- Then straight into the Add Pet wizard. No account is required.
- After the first pet is saved, ask for notification permission with a one-line reason ('So we can remind you before vaccines and medication are due'). Allow skipping, and explain later in Settings if denied.
- No sign-in prompt here. Sign-in is offered only when the user tries to share or back up.

### 2. Add pet (wizard)

**Purpose:** collect the minimum, then enrich later.

- Step 1, species: a grid of large cards (Dog, Cat, Rabbit, Bird, Reptile, Fish, Small pet, Other). 'Other' opens a text field.
- Step 2, name and photo: name field and a round photo picker (optional, from the library or camera).
- Step 3, dates and size: birthday or adoption date (either, or 'not sure' with an approximate age picker), and a size class selector for dogs (small, medium, large).
- Finish: 'Add suggested care schedule?' with a preview list (for example, annual vaccine, monthly preventive). The user toggles items off before accepting. Always include a 'check with your vet' note.
- Edit mode reuses the same fields on one scrollable form, plus breed, microchip, allergies, vet contact, and insurance.

### 3. Today (home)

**Purpose:** what needs doing now.

- Top: greeting and date.
- **Overdue** section (red accent), then **Due today**, then **Coming up (next 7 days)**. Each task is a row: pet avatar, title, time, and a circular check button.
- Tap the check to complete (see flow in screen 7). Swipe left to snooze (options: 1 hour, tonight, tomorrow, next week). Swipe right to skip.
- Below the lists: a **Memory card** ('One year ago: Mochi's first beach day') when one exists.
- A compact **At a glance** strip: next vaccine date, last weight, this month's spending.
- Empty state: 'All caught up' with a button to add a task.
- The shared household shows who completed a task ('Done by Anna, 8:02 am') and removes it from everyone's list after sync.

### 4. Timeline

**Purpose:** the pet's life as one scrolling feed. This is the signature screen.

- Vertical feed, newest first, grouped under sticky month headers ('March 2027'), with a thin vertical line and a colored dot per pet.
- Each entry is an event card. Photo events show a thumbnail from the linked library. Milestones have a bigger, celebratory card.
- Filter bar: pet chips plus a type filter sheet (vaccine, vet visit, weight, medication, expense, milestone, note, photo). Search icon searches titles and notes.
- Pull to refresh when sync is on.
- Auto entries appear in the feed in a lighter style: birthdays and anniversaries ('Day 1,000 together').
- Empty state: 'Your timeline starts here' and an Add first event button.

### 5. Add event (sheet and forms)

**Purpose:** logging in two taps.

- Tapping **+** opens a bottom sheet with a grid of type tiles: Vaccine, Vet visit, Weight, Medication, Expense, Milestone, Note, Photo. A pet selector sits at the top (defaults to the current filter, or the last used pet).
- Each tile opens a short form. Common fields: date and time (default now), pet, note.
- **Vaccine:** name (suggestions by species), date given, next due date (auto-suggested), vet, cost (optional). Offers to create the follow-up reminder.
- **Vet visit:** reason, vet or clinic, cost, notes, next visit date.
- **Weight:** one big numeric input with unit toggle (kg and lb), date. Shows the previous weight and the change right below the field.
- **Medication:** name, dose as free text (the app never suggests doses), frequency, start and end date, reminder times. Creates a medication course plus reminders.
- **Expense:** amount, category, pet, note, optional receipt photo. Currency defaults from the device.
- **Milestone:** quick chips ('First snow', 'Learned to sit', 'New home', 'Met a friend') plus custom text, date, optional photo from the library.
- **Note:** title and body.
- **Photo:** pick from the library; stores a reference and a small thumbnail.
- A **Save** button is always pinned at the bottom. Unsaved changes prompt a confirm on back.

### 6. Event detail and edit

- Header with event type icon, title, and pet. Body shows all fields, the creator and created time (in shared households), and any attachments.
- Actions: Edit, Duplicate, Delete (soft delete, with an Undo snackbar).
- If the event came from a reminder, show a link to that reminder.

### 7. Reminders

**Calendar view** (reached from Today through a calendar icon)

- Month grid with colored dots per pet on days with tasks, and a day list below the grid. Week view as an alternative.
- Tap a day to see its tasks. Long press a date to add a task for it.

**Add and edit reminder**

- Fields: pet, title, type (vaccine, medication, preventive, grooming, checkup, food, custom), first due date and time, repeat (none, every N days, weeks, months, years), lead time (on the day, 1 day, 1 week before), notes, and 'repeat until done' toggle.
- A **Suggested schedules** list per species appears above the form for one-tap creation.
- Preview line: 'Next: 14 Mar 2027, then every 3 months'.

**Complete flow**

- Checking a task creates an event of the matching type, stamped now, and advances the reminder to its next due date.
- A small snackbar offers **Add details** (cost, note, photo) and **Undo**. Details are never forced.
- Skipped tasks are logged as skipped, so the record stays honest.

### 8. Pets list

- List of pet cards: photo, name, species and age, and a status chip ('Vaccine due in 5 days', 'All up to date').
- Add pet button, and a reorder handle. Archive a pet (hide without deleting) from a card's menu.
- Archived pets are in a collapsed section at the bottom, with a Memorial option for pets who passed away (keeps the timeline, stops reminders, and offers a memory book later).

### 9. Pet profile

Header: large photo, name, age, species, breed, and an Edit button.

- **Overview tab:** next tasks, latest weight, life-stage label, key facts (microchip, allergies, vet contact, insurance), and the Pet passport button.
- **Health tab:** weight chart with the healthy-range band, vaccine status list (up to date, due soon, overdue), active medications, and vet visits.
- **Records tab:** documents and receipts (local files with thumbnails), and the vet summary export.
- **Costs tab:** this pet's totals (month, year, lifetime) and category split.
- A timeline preview for just this pet sits at the bottom of Overview, with a 'See all' link.

### 10. Weight and health charts

- Line chart with date range chips (3 months, 1 year, all time) and a shaded healthy-range band by species and size class.
- A plain-language line under the chart ('Up 0.4 kg since last month'). If the change crosses a threshold (more than 10% in 30 days), show a gentle banner: 'This is a bigger change than usual. Consider mentioning it to your vet.'
- Tapping a point opens that weight event.
- A floating Add weight button.

### 11. Costs

- Month selector at the top with the total for that month.
- Bar chart of the last 12 months, and a donut or horizontal bars for categories.
- Per-pet breakdown rows, and lifetime total per pet ('Mochi: $9,300 since adoption').
- Expense list below, grouped by day, with search and a category filter.
- Later: budget setting with an over-budget warning, and an insurance claims tracker.

### 12. Memories and milestones

- Reached from the Today memory card and from the Pets tab.
- A vertical gallery of memory cards: 'On this day', anniversaries, and milestone counts ('4 years of on-time vaccines').
- Share a memory as an image card (on-device render, no upload).
- Year in review (later): a swipeable story format summarizing visits, weight changes, spending, and highlights.

### 13. Vet summary and pet passport

- **Vet summary:** pick pet and date range, choose sections (vaccines, weight, medications, visits, allergies), preview, then export as PDF through the system share sheet.
- **Pet passport:** a single clean page with the essentials for sitters and boarding. Share as PDF or, once sharing is enabled, as a read-only link with an expiry.

### 14. Household

- Header: household name (editable by owner) and a member list with avatars, roles, and last active.
- **Invite** button creates a code and link with a role (member or viewer) and expiry (24 hours or 7 days). Share through the system share sheet or show a QR code.
- Pending invites list with Revoke.
- Member row actions: change role, remove (owner only).
- Switcher sheet (from the top bar): lists up to two households, the active one checked, and a 'Join another household' row (disabled with an explanation when the limit is reached).
- Leave household: if the user is the owner, require transferring ownership first.

### 15. Join household

- Opens from an invite link or the 'I have a code' action. A large code input with automatic formatting and paste detection.
- After the code is accepted, a confirm card shows household name, owner, and role being granted, with **Join** and **Cancel**.
- Errors in plain words: 'This code has expired', 'This code was already used', 'You've reached the household limit'.

### 16. Sign in and account

- Shown only when a feature needs an account (sharing, backup, multi-device sync) or from Settings.
- Sign in with Apple and Continue with Google buttons. One sentence explaining what the account is for.
- After sign-in, the existing local data is offered for upload to the active household ('Back up your data now').
- Account screen: name, email, linked providers, sign out, and delete account.

### 17. Settings and notification help

- Sections: Notifications (default reminder time, lead times, quiet hours), Units and currency, Appearance, Households, Data (export, backup, delete), Subscription, Privacy policy, Terms, Support, Version.
- **Notification help** appears if permissions are denied or delivery looks restricted: short steps to enable notifications, and on Android battery optimization guidance.

### 18. Paywall

- Shown when a user taps a premium action (second pet, inviting a member, backup, document storage), never at launch.
- Content: one line on the benefit that was just tapped, three to four benefit rows, price options (yearly and lifetime), **Restore purchases**, and a close button.
- Free users keep full access to everything they already have.

### 19. Export, backup, and delete data

- Export all data as JSON and CSV (always free).
- Backup status (when subscribed): last sync time, storage used, and Back up now.
- Delete account: explains what is removed (account, households you own, uploaded media), requires a typed confirm, and confirms by email.

# Part 2: Backend design

## 2.1 Principles

- The mobile app is local-first. The server provides accounts, households, sharing, sync, shared media, push, and entitlements. It is never required for basic use.
- Every request is authorized against household membership in one place.
- The server is a replicated store, not the source of reminder logic. Reminders fire locally.
- Keep the first version small: one Rust service, one MySQL database, Redis, and one object storage bucket.

## 2.2 Architecture

```
Flutter app  --HTTPS-->  Axum API  -->  MySQL (primary data)
                           |-->  Redis (rate limits, short-lived codes, locks)
                           |-->  S3-compatible storage (shared photos, documents)
                           |-->  FCM (push)
                           '-->  RevenueCat webhooks (entitlements)
                         Worker (same binary, separate task): outbox, push, cleanup
```

**Code layout** (a Cargo workspace using the layers you already use):

- `api`: Axum routers, extractors, DTOs, OpenAPI via utoipa.
- `service`: business rules (households, invites, sync, entitlements).
- `repo`: sqlx repositories for MySQL.
- `adapters`: Apple and Google token verifiers, FCM client, object storage, RevenueCat client.
- `worker`: outbox processor and scheduled cleanup jobs.
- `common`: errors, config, ids, time.

## 2.3 Authentication

1. The app signs in with Apple or Google and sends the provider ID token to `POST /v1/auth/apple` or `/v1/auth/google`.
2. The server verifies the token (signature through the provider's published keys, audience, expiry, nonce) and finds or creates the user by provider subject ID.
3. It returns a short-lived access JWT (15 minutes) and an opaque refresh token (60 days).
4. Refresh tokens are stored hashed, rotate on every use, and are tied to a device record. Reuse of an old refresh token revokes the whole token family.
5. Access JWT claims: user id, device id, expiry. Membership and roles are checked from the database per request, never trusted from the token.

Apple requires account deletion from inside the app, so the delete endpoint is part of v1.

## 2.4 Data model (MySQL)

IDs are UUIDs stored as BINARY(16). All timestamps are UTC DATETIME(3).

```sql
users(id, display_name, email, created_at, deleted_at)
user_identities(id, user_id, provider, provider_subject, UNIQUE(provider, provider_subject))
devices(id, user_id, platform, push_token, app_version, last_seen_at)
refresh_tokens(id, user_id, device_id, family_id, token_hash, expires_at, revoked_at)

households(id, name, owner_id, created_at, updated_at, deleted_at)
memberships(household_id, user_id, role, joined_at, PRIMARY KEY(household_id, user_id))
invites(code, household_id, role, created_by, expires_at, max_uses, used_count, revoked_at)

pets(id, household_id, name, species, breed, birth_date, adoption_date, size_class,
     microchip, photo_media_id, notes, created_by, created_at, updated_at, deleted_at)
events(id, household_id, pet_id, type, occurred_at, title, note, value, amount_minor,
       currency, media_id, reminder_id, created_by, created_at, updated_at, deleted_at)
reminders(id, household_id, pet_id, title, event_type, anchor, repeat_every, repeat_unit,
          next_due, lead_days, status, created_by, created_at, updated_at, deleted_at)

media(id, household_id, uploaded_by, object_key, thumb_key, mime, size_bytes,
      created_at, deleted_at)

change_log(seq BIGINT AUTO_INCREMENT PRIMARY KEY, household_id, entity, entity_id, op, changed_at)
INDEX(household_id, seq)

entitlements(user_id, plan, source, expires_at, updated_at)
notification_outbox(id, household_id, target_user_id, kind, payload, created_at,
                    sent_at, attempts)
audit_log(id, user_id, household_id, action, detail, created_at)
```

Rules:

- A user can have at most two active memberships. Enforce it inside the join transaction, with the limit read from config so it can change later.
- Each household has exactly one owner. Ownership transfer is an explicit endpoint.
- Row-level soft deletes (`deleted_at`) so deletions replicate. A cleanup job purges rows after a retention window (for example, 30 days after deletion).
- Money is stored as integer minor units plus an ISO currency code.

## 2.5 API (v1, JSON, OpenAPI documented)

All household routes check that the caller is a member with sufficient role.

| Area | Endpoint | Notes |
| --- | --- | --- |
| Auth | POST /v1/auth/apple, /v1/auth/google | Returns tokens |
| Auth | POST /v1/auth/refresh | Rotates refresh token |
| Auth | POST /v1/auth/logout | Revokes device tokens |
| Account | GET /v1/me | Profile, memberships, entitlements |
| Account | PATCH /v1/me | Display name |
| Account | DELETE /v1/me | Deletes account and owned households |
| Devices | PUT /v1/devices/{id} | Register push token |
| Households | POST /v1/households | Create, caller becomes owner |
| Households | GET /v1/households/{id} | Details and members |
| Households | PATCH /v1/households/{id} | Rename (owner) |
| Households | POST /v1/households/{id}/transfer | Transfer ownership |
| Households | POST /v1/households/{id}/leave | Not allowed for the owner |
| Members | PATCH, DELETE /v1/households/{id}/members/{userId} | Role change and removal (owner) |
| Invites | POST /v1/households/{id}/invites | Create code (owner) |
| Invites | DELETE /v1/households/{id}/invites/{code} | Revoke |
| Invites | GET /v1/invites/{code} | Preview household name and role |
| Invites | POST /v1/invites/{code}/redeem | Join |
| Sync | GET /v1/households/{id}/changes?since=SEQ&limit=500 | Pull |
| Sync | POST /v1/households/{id}/changes | Push |
| Media | POST /v1/households/{id}/media | Returns a presigned upload URL |
| Media | GET /v1/media/{id} | Redirect to a short-lived signed URL |
| Share | POST /v1/households/{id}/pets/{petId}/share | Read-only passport link |
| Billing | POST /v1/webhooks/revenuecat | Updates entitlements |
| Data | GET /v1/me/export | Full data export |
| Health | GET /healthz, /readyz | Probes |

Conventions: `Authorization: Bearer`, an `X-Request-Id` header echoed in logs, cursor-based pagination, and consistent error bodies with a stable `code` field (for example `invite_expired`, `household_limit_reached`).

## 2.6 Invites

- Code: 8 characters from an alphabet without ambiguous characters, generated with a CSPRNG.
- Redeem inside one database transaction: lock the invite row, check expiry, revocation, and use count, check the user's membership count against the limit, insert the membership, increment `used_count`, and append a change-log entry.
- Rate limits in Redis: for example 10 redeem attempts per user per hour and per IP, with an increasing penalty after repeated failures.
- Preview endpoint returns only the household name, owner display name, and role, so a leaked code reveals almost nothing.
- Universal link format: `https://<domain>/join/<code>`. The site hosts the Apple association file and Android asset links file, and falls back to a small web page that explains the app.

## 2.7 Sync protocol

Goal: simple and robust, not real-time collaborative editing.

**Pull:** the client sends the last `seq` it has seen for the household. The server returns all change-log entries after that seq, joined to the current rows (including soft-deleted ones), plus the new highest `seq`. Repeat while `has_more` is true.

**Push:** the client sends a batch of changed rows, each with `entity`, `id`, the full row data, and its `updated_at`. The server, in one transaction per batch:

1. Verifies membership and role (viewers cannot push).
2. Validates each row (household id matches, pet exists, field limits).
3. Applies last-write-wins per row by comparing `updated_at` (ties broken by server time).
4. Writes the row and a change-log entry for each applied change.
5. Returns applied ids, rejected ids with reasons, and the new `seq`.

**Details**

- Client-generated UUIDs make creates idempotent. Retrying a batch is safe.
- A client with old data after a long time offline pulls first, then pushes.
- Clock skew: the server clamps `updated_at` values that are far in the future.
- Initial upload when a local user first signs in is just a push of every local row.
- Page sizes and payload limits prevent abuse (for example, 500 rows and 1 MB per request).

## 2.8 Media

- Photos stay on the device by default. Upload happens only for shared photos, documents, or cloud backup, and only for users with the matching entitlement.
- Flow: the app asks for an upload URL, the server checks quota and MIME type, returns a presigned PUT URL (valid for 10 minutes), the app uploads straight to object storage, then confirms, and the server records the `media` row.
- The app generates thumbnails (about 400 px) before upload. Downloads use short-lived signed URLs.
- Quotas per household (for example, 2 GB on the paid plan). A cleanup job deletes objects for soft-deleted media after the retention window.

## 2.9 Push notifications

- Reminders fire locally. The server pushes only for shared-household events: a member completes a task, a new member joins, or an invite is accepted.
- Writers add rows to `notification_outbox` in the same transaction as the change. A worker reads unsent rows, resolves the target devices, sends through FCM, and records success or failure.
- Invalid tokens are removed on FCM errors. Retries use exponential backoff and a maximum attempt count.
- Users can mute a household's push notifications in Settings (a per-membership flag).

## 2.10 Entitlements and billing

- RevenueCat is the source of truth for store purchases. Its webhook updates the `entitlements` table, and the server verifies the webhook secret.
- Rule: a household's premium features are enabled when its owner has an active entitlement. Members benefit automatically. This is simple to explain and an easy upsell for the person managing the family.
- Server-side checks guard: more than one pet synced, inviting members, media upload, and document storage. The app checks locally only to decide what to show.
- When an entitlement lapses, data is never deleted. The household becomes read-only for premium features and the user keeps access to export.

## 2.11 Security and privacy

- HTTPS only, HSTS, and strict CORS (the app is native, so the API does not need browser origins).
- Authorization is centralized in an Axum extractor that loads the membership and role for the household in the path. Handlers receive an already-authorized context, so forgetting a check is hard.
- Input validation on every DTO, length limits, and allowed enum values.
- Rate limiting in Redis: per IP and per user, with stricter limits on auth and redeem routes.
- Secrets in environment variables or a secrets manager. Database users with least privilege.
- Personal data minimized: only what the features need. Photos and documents are private by default.
- Account deletion: marks the user deleted, removes identities and tokens immediately, deletes or transfers owned households, and purges data after the retention window. Provide `GET /v1/me/export` for portability.
- Audit log for sensitive actions: invites, removals, ownership transfers, deletions.

## 2.12 Operations

- **Deploy:** a container on one small VPS or a container platform, behind a reverse proxy with TLS. Managed MySQL if the budget allows; otherwise a daily automated backup with restore tests.
- **Environments:** local (docker compose with MySQL and Redis), staging, and production. The staging app build points to staging.
- **Migrations:** sqlx migrations, applied automatically on deploy with a backward-compatible rule (add before remove).
- **Observability:** structured logs with the `tracing` crate, request ids, Sentry for errors, and basic metrics (request rate, latency, sync batch size, outbox lag).
- **Testing:** unit tests for services, integration tests against a real MySQL in docker (invite redemption races, sync conflicts, membership limits), and contract tests from the OpenAPI spec.
- **Backups:** daily database snapshots, object storage versioning, and a restore drill before launch.
- **Cost control:** the first version should run for roughly the price of one small server and one object storage bucket until usage grows.

## 2.13 Build order

1. Workspace, config, health endpoints, database migrations, and docker compose.
2. Auth (Apple and Google), refresh tokens, devices, `GET /v1/me`.
3. Households, memberships, and the authorization extractor.
4. Invites with transactional redeem and rate limits.
5. Sync pull and push for pets, events, and reminders, with integration tests.
6. RevenueCat webhook and entitlement checks.
7. Media upload and signed downloads.
8. Outbox, FCM push, and cleanup jobs.
9. Account deletion and data export.
10. Load test the sync path, review security, and prepare production.

## 2.14 Open backend decisions

- Whether premium entitlement belongs to the owner only (recommended) or can be per member.
- Retention window after deletion (suggested 30 days).
- Whether shared pet passport links need a password option.
- Quota numbers for media, and whether free users get a small allowance.
- Managed database versus self-hosted at launch.
