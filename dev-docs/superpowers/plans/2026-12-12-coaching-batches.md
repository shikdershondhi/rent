# Coaching Batches, Students, Fee Ledger, Dashboard & Backup — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the free-text coaching invoice form with batch/student CRUD, a monthly fee ledger with partial/advance payments, a per-batch dashboard, and full-app backup/restore.

**Architecture:** Plain-Dart models + a pure `FeeLedger` computation, persisted as one JSON document (`coaching_db_v1`) in SharedPreferences through `CoachingRepository`. `CoachingController` (ChangeNotifier, provided in `app.dart`) wraps the repository for the UI. `BackupService` dumps/restores every SharedPreferences key to a JSON file via the system save/open dialogs.

**Tech Stack:** Flutter, Dart ≥3.4.3, `provider`, `shared_preferences`, one new file-dialog package (Task 9), `flutter_test`.

**Spec:** `dev-docs/superpowers/specs/2026-12-12-coaching-batches-design.md` — read it first; it holds every behaviour rule. This plan pins names, files, order and tests.

## Global Constraints

- Follow `AGENTS.md`: feature code under `lib/features/coaching/`, `snake_case.dart` files, tests under `test/` with `_test.dart`, `dart format lib test`, Conventional Commit messages (`feat:`, `test:`, `refactor:`), one logical change per commit, commit trailer `Co-Authored-By` line as the orchestrator instructs.
- Storage key `coaching_db_v1`, JSON `{"schemaVersion":1,"batches":[],"students":[],"payments":[],"invoiceCounter":n}`; written with a single `prefs.setString`.
- Month keys are `"YYYY-MM"` strings. Invoice IDs `CF-` + counter padded to 5 digits (`CF-00001`).
- Legacy keys stay readable: `coaching_history_v1` (read-only list), `coaching_invoice_counter_v1` (seed only).
- Currency symbol `৳`. No PII in tests/fixtures — synthetic names like "Student A", phone "0000000000".
- Backup file name `rent_backup_YYYY-MM-DD.json`; `{"app":"rent","backupVersion":1,"exportedAt":ISO8601,"prefs":{key:{"type":"string|int|double|bool|stringList","value":...}}}`.
- Any new dependency: state its license in the commit body; must be permissive (MIT/BSD/Apache).
- Do not touch rent calculator logic (`lib/features/home/`).
- Android build requires JDK 17: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home` (JDK 27 on PATH fails Gradle).

## Review Focus

1. **Payment dated before the student's start month, or student with start month in the future** → no crash; billable months simply empty until start; payment becomes advance credit. (Test in Task 2.)
2. **Fee edited to 0 or a student with fee 0** → months with fee 0 count as Paid, never Partial/Unpaid; no divide-by-zero in summaries. (Test in Task 2.)
3. **Corrupt or missing `coaching_db_v1` JSON** (e.g. manual restore of a bad file) → repository loads an empty DB and does not overwrite the corrupt string until the next successful save; app still opens. (Test in Task 3.)
4. **Restore of a backup produced by a newer `backupVersion` or a non-rent JSON file** → rejected with an error, prefs untouched. (Test in Task 9.)
5. **Duplicate batch name differing only by case/whitespace** → rejected on create and on rename. (Test in Task 3.)

---

### Task 1: Models and YearMonth

**Files:**
- Create: `lib/features/coaching/models/year_month.dart`, `batch.dart`, `student.dart`, `payment.dart`
- Test: `test/coaching/models_test.dart`

**Interfaces:**
- Produces:
  - `class YearMonth implements Comparable<YearMonth>` — `final int year, month;` `YearMonth(this.year, this.month)`, `factory YearMonth.parse(String key)` (throws `FormatException` on bad input), `factory YearMonth.fromDate(DateTime d)`, `String get key` (`"2026-03"`), `YearMonth next()`, `YearMonth previous()`, `bool isBefore/isAfter(YearMonth o)`, `==`/`hashCode`, `String get label` (`"March 2026"`), `static List<YearMonth> range(YearMonth from, YearMonth to)` (inclusive, empty if from>to).
  - `class Batch` — `id, name, classGrade, session, schedule, notes` (String), `defaultMonthlyFee` (double), `createdAt` (DateTime); `toJson()`, `factory Batch.fromJson(Map<String,dynamic>)`, `copyWith(...)`.
  - `class FeeChange { YearMonth fromMonth; double amount; }`, `class InactivePeriod { YearMonth from; YearMonth? to; }` (both with toJson/fromJson).
  - `class Student` — `id, batchId, name, rollId, guardianName, phone, notes` (String), `startMonth` (YearMonth), `feeHistory` (List<FeeChange>, non-empty), `inactivePeriods` (List<InactivePeriod>), `createdAt`; getters `bool get isActive` (no period with `to == null`), `double feeFor(YearMonth m)` (entry with greatest `fromMonth <= m`; if none, first entry), `bool isInactiveIn(YearMonth m)`; toJson/fromJson/copyWith.
  - `class ChargeLine { String label; double amount; }`, `class Payment` — `id, studentId, invoiceId, note` (String), `paidOn` (DateTime, date only), `tuitionAmount` (double), `extras` (List<ChargeLine>), `coverageSnapshot` (String, receipt text of months covered at creation), `createdAt`; `double get total` (tuition + extras); toJson/fromJson/copyWith.

- [ ] **Step 1: Write failing tests** — `YearMonth.parse('2026-03').next().key == '2026-04'`; `YearMonth(2026,12).next() == YearMonth(2027,1)`; `YearMonth.range(YearMonth(2026,11), YearMonth(2027,2)).length == 4`; `YearMonth.parse('2026-13')` throws; student `feeFor` with history `[2026-01:1000, 2026-04:1200]` → 1000 for 2026-03, 1200 for 2026-04 and 2026-09; `isActive` false with open period; JSON round-trip equality (via `toJson()` maps) for Batch, Student, Payment.
- [ ] **Step 2: Run** `flutter test test/coaching/models_test.dart` → FAIL (missing files).
- [ ] **Step 3: Implement the four model files.** Plain immutable classes, no codegen.
- [ ] **Step 4: Run** same command → PASS.
- [ ] **Step 5: Commit** `feat: add coaching batch, student and payment models`

### Task 2: FeeLedger (pure computation)

**Files:**
- Create: `lib/features/coaching/domain/fee_ledger.dart`
- Test: `test/coaching/fee_ledger_test.dart`

**Interfaces:**
- Consumes: Task 1 models.
- Produces:
  - `enum MonthStatus { paid, partial, unpaid, notBillable }`
  - `class MonthLedger { final YearMonth month; final double fee; final double covered; final MonthStatus status; }`
  - `class StudentLedger { final List<MonthLedger> months; final double outstanding; final double advanceCredit; MonthLedger? monthOf(YearMonth m); }`
  - `class FeeLedger { static StudentLedger compute(Student s, List<Payment> payments, {required YearMonth asOf}); static List<YearMonth> coverageOf(Student s, List<Payment> before, Payment p, {required YearMonth asOf}); }` — `coverageOf` returns the months the new payment `p` fills, given earlier payments (used for the receipt snapshot).

Algorithm (spec "Ledger rules"): billable months = `YearMonth.range(s.startMonth, asOf)` minus months where `s.isInactiveIn(m)`. Sort payments by `paidOn` then `createdAt`. Pool = Σ tuitionAmount. Fill billable months oldest-first with `min(pool, fee)`. Status: fee == 0 → paid; covered >= fee → paid; covered > 0 → partial; else unpaid. `outstanding` = Σ(fee − covered) over billable months; `advanceCredit` = leftover pool. `months` includes `notBillable` entries for inactive months inside the range (fee 0, covered 0). Extras never enter the pool.

- [ ] **Step 1: Write failing tests** (fee 1000, start 2026-01, asOf 2026-03 unless stated):
  - no payments → 3 unpaid, outstanding 3000, credit 0
  - one payment 1500 → Jan paid, Feb partial (covered 500), Mar unpaid, outstanding 1500
  - payment 4000 → all paid, credit 1000
  - payment paid in May for asOf 2026-03 counts (as-of-today view): ledger uses all payments regardless of paidOn
  - fee change to 1200 from 2026-03, payment 2000 → Jan, Feb paid; Mar unpaid fee 1200; outstanding 1200
  - inactive period 2026-02..2026-02 → Feb notBillable, outstanding 2000
  - open inactive period from 2026-03 → Mar notBillable
  - **Review Focus 1:** start 2026-06, asOf 2026-03, payment 500 → months empty, outstanding 0, credit 500
  - **Review Focus 2:** fee 0 → status paid, outstanding 0
  - extras-only payment (tuition 0, extras 300) → outstanding unchanged
  - `coverageOf` for second payment 700 after first 1500 → `[2026-02, 2026-03]`
- [ ] **Step 2: Run** `flutter test test/coaching/fee_ledger_test.dart` → FAIL.
- [ ] **Step 3: Implement** `fee_ledger.dart`.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: add coaching fee ledger computation`

### Task 3: CoachingRepository

**Files:**
- Create: `lib/features/coaching/data/coaching_repository.dart`
- Test: `test/coaching/coaching_repository_test.dart`

**Interfaces:**
- Consumes: Task 1 models.
- Produces:
  - `class CoachingException implements Exception { final String message; }`
  - `class CoachingRepository` — `static const storageKey = 'coaching_db_v1'; static const legacyCounterKey = 'coaching_invoice_counter_v1';`
    `Future<void> load()` (empty DB on missing/corrupt JSON — corrupt string left in prefs until next save; on first load with no DB, seed `invoiceCounter` from legacy key, default 0),
    getters `List<Batch> batches`, `List<Student> students`, `List<Payment> payments` (unmodifiable),
    `List<Student> studentsIn(String batchId)`, `List<Payment> paymentsOf(String studentId)`,
    `Future<Batch> addBatch(Batch)`, `Future<void> updateBatch(Batch)`, `Future<void> deleteBatch(String id)`,
    `Future<Student> addStudent(Student)`, `Future<void> updateStudent(Student)`, `Future<void> deleteStudent(String id)`,
    `Future<Payment> addPayment(Payment)` (assigns `invoiceId` = next `CF-#####`, increments counter, persists atomically), `Future<void> updatePayment(Payment)` (keeps invoiceId), `Future<void> deletePayment(String id)` (counter not decremented),
    `String newId()` (microseconds timestamp + random suffix; no new dependency).
  - Guard messages (exact copy): deleteBatch with students → `CoachingException('Remove or move the $n students first.')`; deleteStudent with payments → `CoachingException('This student has payments. Mark them inactive instead.')`; duplicate batch name (trimmed, case-insensitive) → `CoachingException('A batch with this name already exists.')`; addStudent with unknown batchId → `CoachingException('Batch not found.')`.
  - Every mutation writes the whole DB with one `prefs.setString(storageKey, jsonEncode(...))`.

- [ ] **Step 1: Write failing tests** using `SharedPreferences.setMockInitialValues`: CRUD round-trip survives a fresh `load()`; deleteBatch blocked with 1 student (message contains "1 students"), allowed with 0; deleteStudent blocked with a payment, allowed without; invoice IDs `CF-00001`, `CF-00002`; legacy seed: mock `{'coaching_invoice_counter_v1': 7}` → first payment `CF-00008`; deleting a payment then adding → next ID still increments; **Review Focus 3:** mock `{'coaching_db_v1': '{not json'}` → `load()` gives empty lists, prefs value still `'{not json'`; **Review Focus 5:** add "Batch A" then " batch a " → throws, rename another batch to "BATCH A" → throws.
- [ ] **Step 2: Run** `flutter test test/coaching/coaching_repository_test.dart` → FAIL.
- [ ] **Step 3: Implement** repository.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: add coaching repository with delete guards`

### Task 4: CoachingController rewrite + app wiring

**Files:**
- Modify: `lib/features/coaching/coaching_controller.dart` (replace form-state controller)
- Modify: `lib/app.dart` (provider create → `CoachingController()..load()`)
- Modify: `lib/features/dashboard/settings_tab.dart` (Clear Saved History calls `coachingController.clearLegacyHistory()`)
- Test: `test/coaching/coaching_controller_test.dart`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: `class CoachingController extends ChangeNotifier` with
  `CoachingController({CoachingRepository? repository})`, `Future<void> load()` (repo load + legacy history), `bool get isLoaded`,
  pass-through CRUD returning the repo futures and calling `notifyListeners()` (`addBatch, updateBatch, deleteBatch, addStudent, updateStudent, deleteStudent, deactivateStudent(String id, YearMonth from), reactivateStudent(String id, YearMonth from)` — reactivate closes open period with `to = from.previous()`, `changeStudentFee(String id, double amount, YearMonth from)` — appends/replaces FeeChange for that month),
  `Future<Payment> recordPayment({required String studentId, required double tuitionAmount, required DateTime paidOn, List<ChargeLine> extras, String note})` (computes `coverageSnapshot` via `FeeLedger.coverageOf`, e.g. `"Jan 2026 (full), Feb 2026 (500 of 1000)"`, then repo.addPayment),
  `updatePayment(Payment)`, `deletePayment(String id)`,
  queries `List<Batch> get batches`, `List<Student> studentsIn(String batchId)`, `List<Payment> paymentsOf(String studentId)`, `Student? studentById(String)`, `Batch? batchById(String)`, `StudentLedger ledgerFor(String studentId, {YearMonth? asOf})` (default current month), `BatchMonthSummary summaryFor(String batchId, YearMonth month)`, `List<Payment> get allPaymentsNewestFirst`,
  legacy: `List<String> get legacyHistory`, `Future<void> clearLegacyHistory()` (removes `coaching_history_v1` only; does NOT reset any counter).
  - `class BatchMonthSummary { int paid, partial, unpaid; double expected, collected; List<StudentMonthRow> rows; }`, `class StudentMonthRow { Student student; MonthStatus status; double fee, covered, outstandingToday; }` — expected = Σ fee of students billable that month; collected = Σ covered for that month; outstandingToday = `ledgerFor(id).outstanding` (asOf current month). Put these two classes in `lib/features/coaching/domain/batch_summary.dart`.
- Old form members (`nameController`, `calculateTotalBill`, drafts, etc.) are removed; the old form widget is deleted in Task 6, so keep the old `coaching_form.dart` compiling until then by deleting it in this task only if nothing else imports it — otherwise leave a stub. Simplest: delete `coaching_form.dart` and `coaching_history_dialog.dart` here and make `coaching_screen.dart` show a temporary `Center(child: Text('Coaching'))` until Task 5.

- [ ] **Step 1: Write failing tests**: recordPayment 1500 for fee-1000 student started 2 months ago → snapshot contains "(full)" and "(500 of 1000)"; summaryFor with 3 students (paid / partial / none) → counts 1/1/1, expected 3000, collected 1500; deactivateStudent then summary → student excluded from expected; clearLegacyHistory leaves `coaching_db_v1` and payments intact; listeners notified on addBatch.
- [ ] **Step 2: Run** `flutter test test/coaching/coaching_controller_test.dart` → FAIL.
- [ ] **Step 3: Implement** controller, summary classes, app/settings wiring, remove old form files.
- [ ] **Step 4: Run** `flutter test && flutter analyze` → all PASS, no errors (update `test/widget_test.dart` only if it breaks; it targets the rent tab and should not).
- [ ] **Step 5: Commit** `refactor: rebuild coaching controller on repository and ledger`

### Task 5: Coaching hub + Batches UI

**Files:**
- Modify: `lib/features/coaching/coaching_screen.dart` (AppBar title "Coaching", `DefaultTabController` 3 tabs: `Collect Fee`, `Dashboard`, `Batches`)
- Create: `lib/features/coaching/screens/batches_screen.dart`, `batch_detail_screen.dart`, `batch_form_screen.dart`, `student_form_screen.dart`
- Test: `test/coaching/batches_ui_test.dart`

**Interfaces:**
- Consumes: Task 4 controller (via `Provider.of<CoachingController>`/`context.watch`).
- Produces: `BatchesScreen()`, `BatchDetailScreen({required String batchId})`, `BatchFormScreen({Batch? batch})`, `StudentFormScreen({required String batchId, Student? student})` — routes pushed with `Navigator.push(MaterialPageRoute)`. Collect Fee and Dashboard tabs show placeholders until Tasks 6–7.
- UI per spec "UI → Batches tab": batch cards (name, class, student count, `৳` default fee), FAB "Add batch"; detail: searchable student list, FAB "Add student", app-bar menu Edit / Delete (delete shows `CoachingException.message` in a SnackBar when blocked); student row menu: Edit / Mark inactive (or Reactivate) / Delete. Student form fields: name (required), roll/ID, guardian, phone (digits), batch dropdown (edit only), start month picker, monthly fee (prefilled with batch default; on edit, changing it asks "Apply from which month?" defaulting to current month → `changeStudentFee`), notes. Style with `AppTheme` colours and existing card shapes.

- [ ] **Step 1: Write failing widget tests** (pump `RentApp` with mock prefs, go to Coaching tab → Batches): add batch "Batch A" fee 1000 → card visible; open it, add student "Student A" → listed; Delete batch → SnackBar text "Remove or move the 1 students first."; batch still listed.
- [ ] **Step 2: Run** `flutter test test/coaching/batches_ui_test.dart` → FAIL.
- [ ] **Step 3: Implement** the screens.
- [ ] **Step 4: Run** `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: add batch and student management screens`

### Task 6: Collect Fee flow + receipt

**Files:**
- Create: `lib/features/coaching/screens/collect_fee_screen.dart`, `payment_form_screen.dart`
- Create: `lib/features/coaching/widgets/receipt_dialog.dart` (receipt card + Copy / Share / Save Image, extracted from the deleted `coaching_form.dart` — recover the original from `git show 318bb63:lib/features/coaching/widgets/coaching_form.dart` (`_previewData` and receipt helpers, lines ~470–854) and reuse its look, share text, `image_gallery_saver_plus` save path and permission handling)
- Test: `test/coaching/collect_fee_ui_test.dart`

**Interfaces:**
- Consumes: Task 4 controller.
- Produces: `CollectFeeScreen()` (tab body), `PaymentFormScreen({required String studentId, Payment? payment})` (also used for edit), `Future<void> showReceiptDialog(BuildContext, {required Payment payment, required Student student, required Batch batch, required StudentLedger ledgerAfter})`.
- Behaviour per spec "Collect Fee tab": batch dropdown (remember last selection in memory) → student list with current-month status chip and outstanding → payment form with summary card (monthly fee, outstanding, advance credit, months due), amount prefilled = outstanding if > 0 else current monthly fee, date default today, extra charge lines (add/remove), note → Save → `recordPayment` → receipt dialog showing invoice ID, `coverageSnapshot`, remaining outstanding. Inactive students listed greyed with "Inactive" chip, still payable.

- [ ] **Step 1: Write failing widget test**: seed via controller (batch + student fee 1000, start current month), Collect Fee → pick batch → tap student → amount field shows `1000` → Save → receipt shows `CF-00001` and `(full)`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: add coaching fee collection flow and receipt`

### Task 7: Dashboard + Student detail

**Files:**
- Create: `lib/features/coaching/screens/coaching_dashboard_screen.dart`, `student_detail_screen.dart`
- Test: `test/coaching/dashboard_ui_test.dart`

**Interfaces:**
- Consumes: `CoachingController.summaryFor`, `ledgerFor`, `paymentsOf`; `PaymentFormScreen`, `showReceiptDialog`, `StudentFormScreen`.
- Produces: `CoachingDashboardScreen()` (tab body), `StudentDetailScreen({required String studentId})`.
- Per spec "Dashboard tab": batch selector, month selector (prev/next arrows + label, default current month), summary row `Paid n · Partial n · Unpaid n · Collected ৳ · Expected ৳`, filter chips All/Paid/Partial/Unpaid, rows with status + outstanding today. Detail: profile, month-by-month ledger (newest first), payment history (tap → receipt; long-press/menu → edit/delete with confirm), buttons "Collect fee" and "Edit".

- [ ] **Step 1: Write failing widget test**: 2 students, one paid → dashboard shows `Paid 1`, `Unpaid 1`; filter Unpaid → only unpaid student visible; tap paid student → detail shows payment `CF-00001`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: add coaching dashboard and student detail`

### Task 8: History tab update

**Files:**
- Modify: `lib/features/dashboard/history_tab.dart` (`_buildCoachingHistoryList`)
- Test: `test/coaching/history_ui_test.dart`

**Interfaces:**
- Consumes: `allPaymentsNewestFirst`, `legacyHistory`, `showReceiptDialog`.
- Coaching list: new payments (invoice ID, student, batch, total, date; tap → receipt), then section header "Older invoices (read-only)" with legacy text entries (share allowed, no delete-from-ledger). Settings "Clear Saved History" dialog copy updated to: "This will delete saved rent invoices and older coaching invoices. Batches, students and payments are kept."

- [ ] **Step 1: Failing test**: mock prefs with one legacy entry + one recorded payment → History coaching tab shows both, header text present.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: show structured coaching payments in history`

### Task 9: Backup & restore

**Files:**
- Modify: `pubspec.yaml` (file dialog package)
- Create: `lib/core/backup/backup_service.dart`
- Modify: `lib/features/dashboard/settings_tab.dart` (section "Backup & Restore")
- Test: `test/backup/backup_service_test.dart`

**Interfaces:**
- Produces:
  - `class BackupException implements Exception { final String message; }`
  - `class BackupSummary { int batches, students, payments, rentInvoices; DateTime exportedAt; }`
  - `class BackupService` — `static Future<String> buildBackupJson()` (all prefs keys, typed per Global Constraints), `static BackupSummary parseAndValidate(String json)` (throws `BackupException('Not a Rent app backup.')` if `app != 'rent'`, `BackupException('This backup was made by a newer app version.')` if `backupVersion > 1`, `BackupException('Backup file is damaged.')` on bad JSON/types), `static Future<void> restore(String json)` (validate → `prefs.clear()` → write every key with its type), `static Future<bool> exportToFile()` (save dialog, file name `rent_backup_YYYY-MM-DD.json`, returns false if cancelled), `static Future<String?> pickBackupFile()` (open dialog filtered to `.json`, returns content or null).
  - rentInvoices count = length of the rent history string list key used by `HomeController` (read its key constant from `lib/features/home/home_controller.dart`).
- **Package check first (Step 0):** confirm against the package's official docs/changelog that the chosen version can (a) save bytes to a user-chosen location via the system dialog on Android (SAF) and iOS, (b) pick a file and return its bytes. Candidate `file_picker` (MIT) `saveFile(bytes: ...)`; fallback `flutter_file_dialog` (BSD-3 — verify). Do not guess the API; quote the doc you used in the commit body with the license.
- Settings UI: "Export backup" (warning text: "The backup contains students' names and phone numbers. Keep it private.") → SnackBar "Backup saved"; "Restore from backup" → pick → summary dialog "3 batches, 41 students, 212 payments, 18 rent invoices. Replace all data on this phone?" → Replace → `restore` → reload: `ThemePersistence.loadThemeMode()`, `SettingsPersistence.loadSettings()`, `HomeController.loadHistory()`, `CoachingController.load()` → SnackBar "Backup restored". Errors → SnackBar with `BackupException.message`.

- [ ] **Step 0:** verify package API as above; add to `pubspec.yaml`; `flutter pub get`.
- [ ] **Step 1: Failing tests**: mock prefs with one key of each type (string, int, double, bool, stringList) + a `coaching_db_v1` → `buildBackupJson` → reset mock prefs to `{'theme_mode': 'x'}` → `restore` → every original key/value/type restored and `theme_mode` gone; `parseAndValidate` counts batches/students/payments; **Review Focus 4:** `{"app":"other"}` → throws "Not a Rent app backup."; `backupVersion: 2` → throws newer-version message and prefs unchanged; `'{bad'` → "Backup file is damaged."
- [ ] **Step 2: Run** `flutter test test/backup/backup_service_test.dart` → FAIL.
- [ ] **Step 3: Implement** service + settings UI (file dialogs are not unit-tested; keep them thin).
- [ ] **Step 4: Run** `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: add full app backup and restore`

### Task 10: Verification on device

- [ ] **Step 1:** `dart format lib test && flutter analyze` → "No issues found!" (or only pre-existing infos; list any).
- [ ] **Step 2:** `flutter test` → all pass.
- [ ] **Step 3:** Build: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home flutter build apk --debug` → success. Install/run on emulator via the device tools the orchestrator provides.
- [ ] **Step 4:** Manual pass: create batch → add 2 students → collect partial payment → dashboard shows Partial/Unpaid → export backup to Downloads → clear app data → restore from Downloads → data back. Note results.
- [ ] **Step 5:** Commit any formatting fixes `chore: format`.
