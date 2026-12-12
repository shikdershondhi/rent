# Coaching Month Selection, Search & UI Refresh — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user tick which months a payment is for, add student search, replace batch dropdowns with a batch picker sheet, redesign Collect Fee, and give all coaching screens a modern look.

**Architecture:** `Payment.forMonths` drives a per-payment allocation in `FeeLedger.compute` (ticked months first, then FIFO). New shared widgets under `lib/features/coaching/widgets/` are reused by every coaching screen. No storage key or schema version change: `forMonths` is optional in JSON.

**Tech Stack:** Flutter, Dart ≥3.11, `provider`, `shared_preferences`, `flutter_test`. No new dependencies.

**Spec:** `dev-docs/superpowers/specs/2026-12-12-coaching-batches-design.md`, section "Revision 2". Read it first.

## Global Constraints

- Follow `AGENTS.md`: `snake_case.dart`, tests under `test/`, Conventional Commits, one logical change per commit, `dart format` only on files you touch.
- `flutter analyze` must not gain issues (baseline 30 infos). `flutter test` all green.
- No PII in tests: synthetic names ("Student A"), phone "0000000000".
- Do not touch `lib/features/home/` or rent screens. Do not change `coaching_db_v1` key or `schemaVersion`.
- Currency `৳`. Month JSON keys `"YYYY-MM"`.
- Status colours: Paid `AppTheme.secondaryEmerald`, Partial `AppTheme.accentAmber`, Unpaid `AppTheme.dangerRose`, Not billable grey (`onSurfaceVariant`). Works in light and dark theme.
- Batch picker: no `DropdownButtonFormField` left in `lib/features/coaching/`.

## Review Focus

1. **Ticked month already paid by an earlier payment** → money flows to oldest unpaid month, then advance; no double count. (Task 1 test.)
2. **Ticked future month (after asOf)** → month not in `months`, amount in `advanceCredit`, not used for older dues; once asOf reaches it, month is Paid. (Task 1 test.)
3. **Editing a payment that ticked a now-"paid" month** → that month still selectable in the form and pre-ticked. (Task 3 test.)
4. **Search with no match / empty batch** → friendly empty message, no crash. (Task 2 test.)
5. **Old JSON without `forMonths`** loads as `[]` and backup restore still validates. (Task 1 test.)

---

### Task 1: Ticked-month allocation in model, ledger, controller

**Files:**
- Modify: `lib/features/coaching/models/payment.dart`, `lib/features/coaching/domain/fee_ledger.dart`, `lib/features/coaching/coaching_controller.dart`
- Test: `test/coaching/models_test.dart`, `test/coaching/fee_ledger_test.dart`, `test/coaching/coaching_controller_test.dart`

**Interfaces:**
- Produces: `Payment.forMonths` (`List<YearMonth>`, unmodifiable, sorted, de-duplicated; JSON key `forMonths` as list of `"YYYY-MM"`, omitted/absent → `[]`; `copyWith(forMonths:)`).
- Produces: `CoachingController.recordPayment(..., List<YearMonth> forMonths = const [])`.
- Produces: `CoachingController.payableMonths(String studentId, {String? excludingPaymentId}) → List<PayableMonth>`; `PayableMonth {YearMonth month; double fee; double remaining; bool isFuture;}` defined in `lib/features/coaching/domain/fee_ledger.dart`. Range `student.startMonth .. currentMonth+3`, billable months only, `remaining > 0` (computed with the excluded payment removed). Ordered ascending.

- [ ] **Step 1: Failing tests.** In `fee_ledger_test.dart` (student start Jan 2026, fee 1000, asOf Mar 2026 unless stated):
  - `ticked month is paid before older dues`: one payment 1000 `forMonths:[Mar]` → Mar paid, Jan & Feb unpaid, outstanding 2000.
  - `leftover after ticked months goes FIFO`: 1500 `forMonths:[Feb]` → Feb paid, Jan partial 500, Mar unpaid.
  - `ticked month already covered flows to oldest unpaid`: p1 (Jan 5) 1000 `forMonths:[Feb]`, p2 (Jan 6) 1000 `forMonths:[Feb]` → Feb paid, Jan paid, Mar unpaid.
  - `future ticked month is reserved advance`: 1000 `forMonths:[May 2026]` → Jan–Mar unpaid, outstanding 3000, advanceCredit 1000; same payments with asOf May → May paid.
  - `ticked inactive or pre-start month is skipped`: 1000 `forMonths:[Dec 2025]` → Jan paid.
  - `no ticked months equals old pooled FIFO`: existing tests unchanged and passing.
  - `coverageOf includes future ticked months`: before [], p 1000 `forMonths:[Apr]` asOf Mar → `[Apr 2026]`.
  In `models_test.dart`: JSON round-trip with `forMonths` (sorted, de-duped); JSON without key → `[]`.
  In `coaching_controller_test.dart`: `recordPayment(forMonths:[Feb])` snapshot `"Feb 2026 (full)"`; `payableMonths` excludes paid months, includes up to current+3, `excludingPaymentId` re-includes that payment's months.
- [ ] **Step 2:** Run `flutter test test/coaching` → new tests FAIL.
- [ ] **Step 3: Implement.** Allocation algorithm (integer paisa, as today):

```
horizon = max(asOf, max ticked month over all payments)
fee[m] for m in start..horizon (0 & notBillable if inactive)
for p in payments sorted (paidOn, createdAt):
  left = paisa(p.tuition)
  for m in p.forMonths ascending, billable, start<=m<=horizon: take=min(left, fee-cov); cov+=take; left-=take
  for m in start..asOf billable ascending: take=min(left, fee-cov); cov+=take; left-=take
  carry += left
months list = start..asOf only
outstanding = Σ(fee-cov) over m<=asOf
advanceCredit = carry + Σcov over m>asOf
```
  `coverageOf` must compare ledgers computed to `max(asOf, ticked months of p)` so future months appear. Controller `_coverageSnapshot` uses the same horizon; `updatePayment` keeps working with `forMonths` via `copyWith`.
- [ ] **Step 4:** `flutter test` all green; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat: allocate coaching payments to ticked months first`.

### Task 2: Shared coaching UI kit + batch picker + Collect Fee redesign

**Files:**
- Create: `lib/features/coaching/widgets/status_pill.dart`, `initials_avatar.dart`, `stat_tile.dart`, `student_search_field.dart`, `batch_picker.dart`
- Modify: `lib/features/coaching/screens/collect_fee_screen.dart`, `lib/features/coaching/widgets/month_status_chip.dart` (make `MonthStatusChip` render `StatusPill`, keep `MonthStatusLabel`)
- Test: `test/coaching/collect_fee_ui_test.dart`, new `test/coaching/ui_kit_test.dart`

**Interfaces:**
- `StatusPill(MonthStatus status)`; `InitialsAvatar(String name, {MonthStatus? status})` (up to 2 initials, tinted by status colour); `StatTile({required String label, required String value, IconData? icon})`.
- `StudentSearchField({required ValueChanged<String> onChanged})` hint text `Search name, roll or phone`; pure helper `bool matchesStudentQuery(Student s, String q)` (trimmed, case-insensitive substring of name, rollId, phone; empty query matches all).
- `BatchPickerCard({Batch? batch, int studentCount, required VoidCallback onTap})` — gradient card (`primaryIndigo`→`Color(0xFF8B5CF6)`), shows name, `৳<fee> / month · <n> students`, trailing `Change` (or `Select a batch` when null). `Future<String?> showBatchPicker(BuildContext, {String? selectedId})` — modal bottom sheet listing `controller.batches` with fee and student count; tap returns id. Keys: `Key('batch-picker-card')`, `Key('batch-option-<id>')`.

- [ ] **Step 1: Failing tests.** `ui_kit_test.dart`: `matchesStudentQuery` cases (name case-insensitive, roll, phone, no match, empty); `StatusPill` shows label text for each status. `collect_fee_ui_test.dart`: replace dropdown helper with tapping `Key('batch-picker-card')` then `Key('batch-option-<id>')`; add tests: search "zzz" shows `No students match`; filter chip `Unpaid` hides a paid student; stat tiles show `Collected` and `Due` values for current month (`summary.collected`, `summary.expected - summary.collected`).
- [ ] **Step 2:** Run tests → FAIL.
- [ ] **Step 3: Implement** widgets and Collect Fee layout per spec Revision 2 (batch card, stat tiles row, search, filter chips `All n / Unpaid n / Partial n / Paid n`, student cards with avatar, name, `Roll x · Due ৳y` or `Paid up`, status pill, inactive tag). Empty states: `No batches yet`, `No students yet`, `No students match`. Default batch: keep last chosen; if none chosen and exactly one batch, auto-select it.
- [ ] **Step 4:** tests green, analyze clean.
- [ ] **Step 5: Commit** `feat: redesign collect fee with batch picker, search and filters`.

### Task 3: Payment form redesign with month grid

**Files:**
- Modify: `lib/features/coaching/screens/payment_form_screen.dart`
- Create: `lib/features/coaching/widgets/month_grid.dart`
- Test: `test/coaching/collect_fee_ui_test.dart` (or new `payment_form_ui_test.dart`)

**Interfaces:**
- Consumes `payableMonths`, `recordPayment(forMonths:)`, `Payment.forMonths`.
- `MonthGrid({required List<PayableMonth> months, required Set<YearMonth> selected, required ValueChanged<Set<YearMonth>> onChanged})`; tile key `Key('month-<YYYY-MM>')`; tile shows 3-letter month (+ year if not current year), sub-label `৳remaining` or `advance` when `isFuture`.

- [ ] **Step 1: Failing tests:** ticking two months sets Amount field to their remaining sum; saving records `forMonths` equal to ticked set and receipt shows those months; nothing ticked keeps old default (outstanding); manual amount edit after ticking is kept on save; edit screen of a payment with `forMonths:[m]` where m is now paid shows `month-m` tile pre-ticked.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3: Implement** card layout: header (name, `Roll · Batch`, monthly fee, outstanding/advance line); card `Paying for` with `MonthGrid` (or text `No months due` when list empty); card `Amount received` with large `TextFormField` (label `Amount`, prefix `৳ `, keep validator) and breakdown line `<months> fee  ৳x` when ticked; card with Paid on, extra charges, note; bottom `FilledButton` `Save & show receipt` (edit mode: `Save changes`). Keep existing save/receipt flow and error messages.
- [ ] **Step 4:** green, analyze clean.
- [ ] **Step 5: Commit** `feat: pick which months a coaching payment covers`.

### Task 4: Restyle dashboard, batches, batch detail, student detail, student form

**Files:**
- Modify: `lib/features/coaching/screens/coaching_dashboard_screen.dart`, `batches_screen.dart`, `batch_detail_screen.dart`, `student_detail_screen.dart`, `student_form_screen.dart`, `lib/features/coaching/coaching_screen.dart` (segmented tab look)
- Test: `test/coaching/dashboard_ui_test.dart`, `batches_ui_test.dart` (update finders)

- [ ] **Step 1: Failing tests:** dashboard uses `batch-picker-card` and has `StudentSearchField`; searching filters rows; student form batch field opens `showBatchPicker` (key `Key('student-batch-field')`) and moving a student still works. Update existing tests away from `DropdownButtonFormField`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3: Implement:** dashboard — batch card, month picker row, stat tiles (Paid/Partial/Unpaid counts, Collected/Expected), search, rows with avatar + pill; batches list — cards with gradient initial badge, fee, student count; batch detail — header card with stats, student cards with avatar/pill; student detail — profile header (avatar, roll, phone, batch, fee), month timeline using `StatusPill`, payment cards showing `forMonths` coverage text; coaching hub tabs styled as pill segmented bar matching mockup. Keep every existing action, menu and copy string that tests assert unless the test is updated in this task.
- [ ] **Step 4:** full `flutter test` green, analyze clean, `grep -r DropdownButtonFormField lib/features/coaching` empty.
- [ ] **Step 5: Commit** `feat: modern restyle of coaching screens`.

### Task 5 (controller, not delegated): emulator verification

Build debug APK with JDK 17, install on emulator, walk: pick batch via sheet, search, tick Oct+Nov, save, receipt text, dashboard statuses, dark theme glance. Screenshot results for the user.
