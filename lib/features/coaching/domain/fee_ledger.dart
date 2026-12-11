import 'dart:math' as math;

import '../models/payment.dart';
import '../models/student.dart';
import '../models/year_month.dart';

enum MonthStatus { paid, partial, unpaid, notBillable }

class MonthLedger {
  final YearMonth month;
  final double fee;
  final double covered;
  final MonthStatus status;

  const MonthLedger({
    required this.month,
    required this.fee,
    required this.covered,
    required this.status,
  });
}

class StudentLedger {
  final List<MonthLedger> months;
  final double outstanding;
  final double advanceCredit;

  StudentLedger({
    required List<MonthLedger> months,
    required this.outstanding,
    required this.advanceCredit,
  }) : months = List.unmodifiable(months);

  MonthLedger? monthOf(YearMonth m) {
    for (final entry in months) {
      if (entry.month == m) return entry;
    }
    return null;
  }
}

class FeeLedger {
  // Arithmetic runs in integer paisa so decimal fees never leave float dust.
  static int _paisa(double amount) => (amount * 100).round();
  static double _taka(int paisa) => paisa / 100;

  static StudentLedger compute(Student s, List<Payment> payments,
      {required YearMonth asOf}) {
    final ordered = payments.toList()
      ..sort((a, b) {
        final byDate = a.paidOn.compareTo(b.paidOn);
        return byDate == 0 ? a.createdAt.compareTo(b.createdAt) : byDate;
      });
    var pool = ordered.fold(0, (sum, p) => sum + _paisa(p.tuitionAmount));
    var outstanding = 0;
    final months = <MonthLedger>[];
    for (final month in YearMonth.range(s.startMonth, asOf)) {
      if (s.isInactiveIn(month)) {
        months.add(MonthLedger(
            month: month, fee: 0, covered: 0, status: MonthStatus.notBillable));
        continue;
      }
      final fee = _paisa(s.feeFor(month));
      final covered = math.min(pool, fee);
      pool -= covered;
      outstanding += fee - covered;
      final status = switch (covered) {
        _ when covered >= fee => MonthStatus.paid,
        > 0 => MonthStatus.partial,
        _ => MonthStatus.unpaid,
      };
      months.add(MonthLedger(
          month: month,
          fee: _taka(fee),
          covered: _taka(covered),
          status: status));
    }
    return StudentLedger(
        months: months,
        outstanding: _taka(outstanding),
        advanceCredit: _taka(pool));
  }

  static List<YearMonth> coverageOf(Student s, List<Payment> before, Payment p,
      {required YearMonth asOf}) {
    final previous = compute(s, before, asOf: asOf).months;
    final updated = compute(s, [...before, p], asOf: asOf).months;
    return [
      for (var i = 0; i < updated.length; i++)
        if (updated[i].covered > previous[i].covered) updated[i].month,
    ];
  }
}
