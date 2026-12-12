import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/coaching_repository.dart';
import 'domain/batch_summary.dart';
import 'domain/fee_ledger.dart';
import 'models/batch.dart';
import 'models/payment.dart';
import 'models/student.dart';
import 'models/year_month.dart';

class CoachingController extends ChangeNotifier {
  static const _legacyKey = 'coaching_history_v1';
  final CoachingRepository _repository;
  final YearMonth Function() _clock;
  bool _isLoaded = false;
  bool _loadError = false;
  List<String> _legacyHistory = const [];
  Future<void> _pending = Future.value();

  CoachingController({
    CoachingRepository? repository,
    YearMonth Function()? clock,
  }) : _repository = repository ?? CoachingRepository(),
       _clock = clock ?? (() => YearMonth.fromDate(DateTime.now()));

  YearMonth get currentMonth => _clock();
  bool get isLoaded => _isLoaded;
  bool get loadFailed => _loadError || _repository.loadFailed;
  List<String> get legacyHistory => _legacyHistory;
  List<Batch> get batches => _repository.batches;
  List<Student> studentsIn(String batchId) => _repository.studentsIn(batchId);
  List<Payment> paymentsOf(String studentId) =>
      _repository.paymentsOf(studentId);
  Batch? batchById(String id) =>
      batches.where((batch) => batch.id == id).firstOrNull;
  Student? studentById(String id) =>
      _repository.students.where((s) => s.id == id).firstOrNull;
  Student _requireStudent(String id) =>
      studentById(id) ?? (throw const CoachingException('Student not found.'));

  List<Payment> get allPaymentsNewestFirst =>
      _repository.payments.toList()..sort((a, b) {
        final byDate = b.paidOn.compareTo(a.paidOn);
        return byDate == 0 ? b.createdAt.compareTo(a.createdAt) : byDate;
      });

  // Include reads used to derive a new receipt or student update in the queue.
  Future<T> _mutate<T>(Future<T> Function() action) {
    final result = _pending.then((_) async {
      final value = await action();
      notifyListeners();
      return value;
    });
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> load() => _mutate(() async {
    try {
      _loadError = false;
      await _repository.load();
      final prefs = await SharedPreferences.getInstance();
      _legacyHistory = List.unmodifiable(
        prefs.getStringList(_legacyKey) ?? <String>[],
      );
    } catch (_) {
      _loadError = true;
    }
    _isLoaded = true;
  });

  Future<void> clearLegacyHistory() => _mutate(() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.remove(_legacyKey)) {
      throw const CoachingException('Could not clear older invoices.');
    }
    _legacyHistory = const [];
  });

  Future<Batch> addBatch(Batch batch) =>
      _mutate(() => _repository.addBatch(batch));
  Future<void> updateBatch(Batch batch) =>
      _mutate(() => _repository.updateBatch(batch));
  Future<void> deleteBatch(String id) =>
      _mutate(() => _repository.deleteBatch(id));
  Future<Student> addStudent(Student student) =>
      _mutate(() => _repository.addStudent(student));
  Future<void> updateStudent(Student student) =>
      _mutate(() => _repository.updateStudent(student));
  Future<void> deleteStudent(String id) =>
      _mutate(() => _repository.deleteStudent(id));

  Future<void> deactivateStudent(String id, YearMonth from) => _mutate(() {
    final student = _requireStudent(id);
    if (!student.isActive) {
      throw const CoachingException('Student is already inactive.');
    }
    return _repository.updateStudent(
      student.copyWith(
        inactivePeriods: [
          ...student.inactivePeriods,
          InactivePeriod(from: from),
        ],
      ),
    );
  });

  Future<void> reactivateStudent(String id, YearMonth from) => _mutate(() {
    final student = _requireStudent(id);
    final open = student.inactivePeriods
        .where((period) => period.to == null)
        .firstOrNull;
    if (open == null) {
      throw const CoachingException('Student is already active.');
    }
    if (from.isBefore(open.from)) {
      throw const CoachingException(
        'Reactivation cannot precede deactivation.',
      );
    }
    return _repository.updateStudent(
      student.copyWith(
        inactivePeriods: [
          for (final period in student.inactivePeriods)
            if (period != open)
              period
            else
              InactivePeriod(from: open.from, to: from.previous()),
        ],
      ),
    );
  });

  Future<void> changeStudentFee(String id, double amount, YearMonth from) =>
      _mutate(() {
        final student = _requireStudent(id);
        if (!amount.isFinite || amount < 0) {
          throw const CoachingException('Enter a non-negative fee.');
        }
        final fees = [
          ...student.feeHistory.where((fee) => fee.fromMonth != from),
          FeeChange(fromMonth: from, amount: amount),
        ]..sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
        return _repository.updateStudent(student.copyWith(feeHistory: fees));
      });

  Future<Payment> recordPayment({
    required String studentId,
    required double tuitionAmount,
    required DateTime paidOn,
    List<YearMonth> forMonths = const [],
    List<ChargeLine> extras = const [],
    String note = '',
  }) => _mutate(() {
    final student = _requireStudent(studentId);
    final before = paymentsOf(studentId);
    final payment = Payment(
      id: '',
      studentId: studentId,
      invoiceId: '',
      paidOn: paidOn,
      tuitionAmount: tuitionAmount,
      forMonths: forMonths,
      extras: extras,
      note: note,
      coverageSnapshot: '',
      createdAt: DateTime.now(),
    );
    return _repository.addPayment(
      payment.copyWith(
        coverageSnapshot: _coverageSnapshot(student, before, payment),
      ),
    );
  });

  String _coverageSnapshot(
    Student student,
    List<Payment> others,
    Payment payment,
  ) {
    final coveredMonths = FeeLedger.coverageEntriesOf(
      student,
      others,
      payment,
      asOf: currentMonth,
    );
    if (coveredMonths.isEmpty) return 'Advance credit';
    return coveredMonths.map(_describeCoverage).join(', ');
  }

  static String _describeCoverage(MonthLedger entry) {
    String amount(double value) =>
        value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0{1,2}$'), '');
    final coverage = entry.status == MonthStatus.paid
        ? 'full'
        : '${amount(entry.covered)} of ${amount(entry.fee)}';
    final month = entry.month;
    return '${month.label.substring(0, 3)} ${month.year} ($coverage)';
  }

  Future<Payment> updatePayment(Payment payment) => _mutate(() {
    final student = _requireStudent(payment.studentId);
    final others = paymentsOf(
      payment.studentId,
    ).where((p) => p.id != payment.id);
    return _repository.updatePayment(
      payment.copyWith(
        coverageSnapshot: _coverageSnapshot(student, others.toList(), payment),
      ),
    );
  });
  Future<void> deletePayment(String id) =>
      _mutate(() => _repository.deletePayment(id));

  StudentLedger ledgerFor(String studentId, {YearMonth? asOf}) =>
      FeeLedger.compute(
        _requireStudent(studentId),
        paymentsOf(studentId),
        asOf: asOf ?? currentMonth,
      );

  List<PayableMonth> payableMonths(
    String studentId, {
    String? excludingPaymentId,
  }) {
    final today = currentMonth;
    final gridEnd = today.next().next().next();
    final payments = paymentsOf(studentId);
    final edited = payments
        .where((p) => p.id == excludingPaymentId)
        .firstOrNull;
    final ticks = edited?.forMonths.toSet() ?? const <YearMonth>{};
    final lastTick = edited?.forMonths.lastOrNull;
    final ledger = FeeLedger.compute(
      _requireStudent(studentId),
      payments.where((p) => p.id != excludingPaymentId).toList(),
      asOf: lastTick != null && lastTick.isAfter(gridEnd) ? lastTick : gridEnd,
    );
    return [
      for (final entry in ledger.months)
        if ((!entry.month.isAfter(gridEnd) && entry.remaining > 0) ||
            (ticks.contains(entry.month) &&
                entry.status != MonthStatus.notBillable))
          PayableMonth(
            month: entry.month,
            fee: entry.fee,
            remaining: entry.remaining,
            isFuture: entry.month.isAfter(today),
          ),
    ];
  }

  BatchMonthSummary summaryFor(String batchId, [YearMonth? month]) {
    final today = currentMonth;
    final selected = month ?? today;
    final rows = <StudentMonthRow>[];
    for (final student in studentsIn(batchId)) {
      final payments = paymentsOf(student.id);
      final current = FeeLedger.compute(student, payments, asOf: today);
      final ledger = selected.isAfter(today)
          ? FeeLedger.compute(student, payments, asOf: selected)
          : current;
      final entry = ledger.monthOf(selected);
      rows.add(
        StudentMonthRow(
          student: student,
          status: entry?.status ?? MonthStatus.notBillable,
          fee: entry?.fee ?? 0,
          covered: entry?.covered ?? 0,
          outstandingToday: current.outstanding,
        ),
      );
    }
    return BatchMonthSummary(rows);
  }
}
