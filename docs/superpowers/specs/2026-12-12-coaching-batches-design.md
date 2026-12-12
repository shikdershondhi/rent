# Coaching: Batches, Students, Fee Ledger, Dashboard, Backup — Design

Date: 2026-12-12 · Branch: `add-student-info`

## Intent

The coaching tab today is a one-off invoice form: student/batch are free text and
each "invoice" is stored as a text blob (`coaching_history_v1`, capped at 50).
Nothing links a payment to a student, so the tutor cannot see who has paid.

The tutor wants a **student fee ledger**: manage batches and the students in each,
record fee payments against a chosen student, see per batch/month who has paid and
who hasn't with full history, and move **all** app data to a new phone.

Success: the tutor opens Dashboard, picks a batch and month, and immediately sees
Paid / Partial / Unpaid per student plus outstanding dues, without typing arrears
by hand.

## Goals

1. Batch CRUD.
2. Student CRUD inside a batch. **A batch with ≥1 student cannot be deleted.**
3. Fee collection flow: select batch → student list → select student → payment form.
4. Dashboard by batch (+ month): paid / partial / unpaid, outstanding dues, each
   student's full info, ledger and payment history.
5. Export / import of the **entire app data** (coaching, rent, settings) for a new phone.

## Non-goals

- Cloud sync, accounts, multi-device live sync.
- Migrating old free-text coaching invoices into structured records.
- Attendance, exams, SMS/WhatsApp reminders.
- Changes to the rent calculator behaviour.

## Anti-goals (failure even if it "works")

- Losing or half-writing data (e.g. batch saved, student list not).
- Dues that must be typed manually and drift from reality.
- An import that silently merges/duplicates or wipes data without confirmation.
- Breaking the existing rent flow, receipt share/copy/save-image, or theme/settings.

## Constraints

- Flutter, existing stack: `provider` + `ChangeNotifier`, `shared_preferences`.
  Follow `AGENTS.md` (feature folders, snake_case files, tests under `test/`).
- Android 10+ scoped storage: a reinstalled app cannot read a Downloads file it did
  not create → import must go through the system document picker (SAF).
- iOS has no Downloads folder → export goes to the Files app there.
- Scale: ~200 students, a few thousand payments over years (few hundred KB JSON).
- New dependencies must be license-checked (org rule).

## Decisions made with the user

| Topic | Decision |
|---|---|
| Fee model | **Monthly fee per student.** Dashboard is per batch per month. |
| Payments | **Partial and advance allowed.** Each payment's tuition amount is applied to the **oldest unpaid month first**; surplus becomes credit on future months. |
| Backup location | **Save to Downloads** (Android, via system save dialog); Files app on iOS. Import via system file picker opened at Downloads. |
| Backup scope | **Everything**: coaching data, rent history, settings/theme, drafts. Import **replaces** all data after a confirmation showing a summary. |
| Dashboard past month | **As things stand today**: later payments count toward earlier months. |
| Storage | **Approach A** (below): one JSON document in SharedPreferences behind a repository. |

## Approaches considered (storage)

- **A. Single JSON document in SharedPreferences (chosen).** Batches, students,
  payments serialized into one key, written in one `setString` → no partial saves.
  No new dependency; backup is trivial. Trade-off: whole dataset in memory, filtering
  in Dart — fine at this scale. Repository interface keeps a later SQLite move cheap.
- **B. `sqflite` (BSD).** Real tables, DB-enforced FK guard, scales further. More code,
  migrations, backup needs table→JSON serialization. Overkill now.
- **C. `drift` (MIT).** Typed SQL with codegen. Adds `build_runner` and generated
  code to a project with none. Overkill now.

## Data model

Key: `coaching_db_v1` → JSON `{ "schemaVersion": 1, "batches": [...], "students": [...], "payments": [...], "invoiceCounter": n }`.
IDs: generated strings (timestamp + random, or the already-transitive `uuid`
package if added as a direct dependency — builder's call). Money stored as numbers
in whole taka (double acceptable, round to 2 dp on display).
Month keys are `"YYYY-MM"` strings.

**Batch**: `id, name (required, unique case-insensitive), classGrade, session,
schedule (free text), defaultMonthlyFee, notes, createdAt`.

**Student**: `id, batchId, name (required), rollId, guardianName, phone,
startMonth (YYYY-MM, required, default current month),
feeHistory: [{fromMonth, amount}] (first entry = startMonth / batch default fee),
inactivePeriods: [{from: YYYY-MM, to: YYYY-MM?}] (open `to` = currently inactive),
notes, createdAt`. Active = no open period. *(my call: supports reactivation; months
inside an inactive period are not billed)*
- Editing the monthly fee **appends** a feeHistory entry effective from a chosen
  month (default: current month); earlier months keep the old fee. *(my call)*
- Inactive students owe nothing for months inside an inactive period; history kept.
  Reactivating closes the open period at the month before reactivation.

**Payment**: `id, studentId, invoiceId (CF-00001 series), paidOn (date), tuitionAmount, extras:
[{label, amount}], note, createdAt`.
- `extras` (exam fee, books…) are recorded and shown on the receipt but are **not**
  part of the monthly-fee ledger. *(my call)*
- `batchId` is not stored on a payment; derived via the student.
- **Invoice counter** lives only in `coaching_db_v1.invoiceCounter`. On first load,
  seed it once from the legacy `coaching_invoice_counter_v1` value so numbering
  continues. "Clear Saved History" must **no longer reset** the coaching counter
  (it would reuse IDs held by stored payments). *(my call)*

## Ledger rules (pure Dart, unit-tested)

For a student, up to a target month (default: current month):
1. Billable months = `startMonth` … target, excluding months inside any inactive period.
2. Fee for month m = the feeHistory entry with greatest `fromMonth ≤ m`.
3. Sort payments by `paidOn`, then `createdAt`; pour each `tuitionAmount` into
   months oldest-first; leftover = credit, which is poured into future months as
   they become billable.
4. Month status: **Paid** (fully covered), **Partial** (0 < covered < fee),
   **Unpaid** (nothing covered), **Not billable** (before start / inside inactive period).
5. Outstanding = Σ(fee − covered) over billable months up to target. Credit shown
   separately ("Advance: ৳X").
6. Ledger is always **recomputed** from data — never stored — so editing or
   deleting a payment stays consistent. The receipt stores a snapshot of the months
   it covered at creation time (text) for sharing. *(my call)*

## CRUD rules

- **Batch delete**: blocked if any student (active or inactive) references it; show
  "Remove or move the N students first."
- **Student delete**: blocked if the student has payments; offer "Mark inactive"
  instead. Students without payments can be deleted with confirmation. *(my call —
  protects payment history)*
- **Move student to another batch**: allowed via edit (batch dropdown). Plain
  `batchId` change: all history follows the student and shows under the new batch;
  the old batch's dashboard no longer lists them. Monthly fee is unchanged unless the
  user edits it (normal fee-change flow). *(my call — moves are rare; no membership
  dates)*
- **Payment edit/delete**: allowed with confirmation (for typos). Invoice ID kept on
  edit; deleted IDs are not reused.

## UI

Coaching tab becomes a hub with a top `TabBar` (3 tabs): *(layout is my call)*

```
┌ Coaching ─────────────────────────────┐
│ [ Collect Fee ] [ Dashboard ] [ Batches ]
```

**Batches tab** — list of batch cards (name, class, student count, default fee);
FAB "Add batch"; tap → Batch detail = student list with search, FAB "Add student",
edit/delete batch in app bar menu. Student row → edit / mark inactive / delete.

**Collect Fee tab** — batch dropdown → student list (name, roll, status chip for
current month, outstanding) → tap student → payment form:
student summary card (monthly fee, outstanding, advance credit, months due),
fields: amount (prefilled = outstanding up to current month, or monthly fee if none
due), payment date (default today), extra charge lines (reuse current pattern),
note. Save → receipt card (reuse existing receipt widget: copy / share / save image)
showing invoice ID, months covered, remaining dues.
The old free-text form fields (name/class/batch/session/month/year/arrears/advance)
go away.

**Dashboard tab** — batch selector + month selector (default current month).
Summary row: Paid n · Partial n · Unpaid n · Collected ৳ · Expected ৳.
**View = as things stand today (user decision):** month status uses *all* payments
recorded so far, regardless of `paidOn` (March paid in May → March shows Paid).
*Expected* = Σ that month's fee over students billable that month. *Collected* =
Σ amount applied to that month's fee (from any payment). Each row also shows the
student's **total outstanding today** (all billable months up to current month).
Filter chips All / Paid / Partial / Unpaid. Student list with status + outstanding.
Tap → **Student detail**: profile info, month-by-month ledger (status, fee, covered),
payment history (tap → receipt), buttons "Collect fee" and "Edit".

**History tab (existing)** — coaching sub-tab lists new payment receipts (newest
first, from structured data); old `coaching_history_v1` entries shown below under
"Older invoices (read-only)". Rent history unchanged.

**Settings tab** — new section "Backup & Restore": *Export backup*, *Restore from
backup*. Existing "Clear Saved History" keeps clearing **invoice histories only**
(rent + legacy coaching); it does **not** delete batches/students/payments. A
separate destructive "Delete all coaching data" is not added. *(my call)*

## Backup / restore

- Format: one file `rent_backup_YYYY-MM-DD.json`:
  `{ "app": "rent", "backupVersion": 1, "exportedAt": ISO8601, "prefs": { key: { "type": "string|int|double|bool|stringList", "value": ... } } }`
  — dumps **all** SharedPreferences keys, so rent history, coaching DB, settings,
  theme and drafts are included without enumerating them.
- Export (Android): system "save as" dialog defaulting to Downloads. iOS: save via
  Files. Needs a package — candidate `file_picker` (MIT). **Builder must verify in
  its docs** that its save-file API writes bytes on Android/iOS in the version used;
  if not, pick an alternative (e.g. `flutter_file_dialog`) and check its license.
  No storage permission should be needed with SAF.
- Import: system picker → parse → validate (`app == "rent"`, known
  `backupVersion`, types) → show summary (batches, students, payments, rent
  invoices) → confirm "Replace all data on this phone?" → clear prefs, write all
  keys, reload all controllers (rent, coaching, theme, settings notifiers).
- Invalid/newer-version file → error message, nothing changed.
- Data is personal (student names, phones): the file is unencrypted JSON; warn in
  the export UI that the file contains student contact info. *(my call)*

## Code layout (proposed)

```
lib/features/coaching/
  models/ batch.dart student.dart payment.dart
  data/ coaching_repository.dart        # load/save coaching_db_v1, CRUD + guards
  domain/ fee_ledger.dart               # pure ledger computation
  coaching_controller.dart              # ChangeNotifier over repository
  screens/ batches_screen.dart batch_detail_screen.dart student_form_screen.dart
           collect_fee_screen.dart payment_form_screen.dart
           dashboard_screen.dart student_detail_screen.dart
  widgets/ receipt_card.dart (extracted from coaching_form.dart) ...
lib/core/backup/ backup_service.dart     # prefs dump/restore + file I/O
```

## Testing

- Unit: fee_ledger (start month, fee change, partial, advance credit, inactive,
  payment deleted), repository guards (batch delete blocked, student delete
  blocked), JSON round-trip, backup dump→restore round-trip incl. all pref types,
  invalid backup rejected.
- Widget: batch create → add student → collect fee → dashboard shows Paid; batch
  delete blocked dialog. Mock SharedPreferences (`setMockInitialValues`).
- `flutter analyze`, `flutter test`; manual run on emulator incl. export to
  Downloads and restore after clearing app data.

## Left to the builder

ID generation, exact widget decomposition, styling consistent with `core/theme.dart`,
search/sort details, month-selector widget, error copy.

---

## Revision 2 — month selection, search, UI refresh (approved 2026-12-12)

**Why:** user feedback after first build: batch dropdown looks off, no student
search on Collect Fee, user wants to say *which month* a payment is for, and
wants Collect Fee redesigned and the coaching UI more modern.

### Month selection (user chose A: tick months)

- `Payment` gains `forMonths` (list of `YYYY-MM`). Absent/empty = auto (old
  behaviour). Existing payments keep working.
- Ledger allocation, payments processed oldest `paidOn` first (then `createdAt`):
  1. Tuition fills the payment's ticked months first, earliest first, each up
     to its remaining fee. Ticked months that are before start or inactive are
     skipped.
  2. Leftover fills oldest unpaid billable month ≤ `asOf` (FIFO).
  3. Remaining is advance credit (later months fill FIFO as they come due).
  - Money ticked for a month after `asOf` stays reserved for that month; it is
    counted in `advanceCredit` and never pays older dues.
  - With no ticked months anywhere the result equals the old pooled FIFO.
- Selectable months in the form: start..current+3, billable only, excluding
  fully paid months (a month paid by the payment being edited stays
  selectable). Ticking fills Amount with the ticked months' remaining sum;
  editable. Nothing ticked → Amount defaults to outstanding (old behaviour).
- Receipt coverage text lists months actually covered, including future ones.

### Search

Search field (name, roll, phone; case-insensitive substring) on Collect Fee
and Dashboard, plus status filter chips on Collect Fee.

### UI refresh (coaching screens only; rent untouched)

- Batch dropdowns replaced by a gradient batch card that opens a bottom-sheet
  batch picker (name, fee, student count). Used on Collect Fee, Dashboard and
  the student form's batch field.
- Shared widgets: status pill (Paid green, Partial amber, Unpaid rose, Not
  billable grey), initials avatar, stat tile, search field.
- Collect Fee: batch card, two stat tiles (collected / due this month),
  search, filter chips (All/Unpaid/Partial/Paid with counts), student cards.
- Payment form: cards — "Paying for" month grid, large amount with breakdown,
  date/charges/note; primary "Save & show receipt" button.
- Batches, batch detail, dashboard, student detail restyled with same widgets.
- Palette stays indigo/emerald from `core/theme.dart`.
