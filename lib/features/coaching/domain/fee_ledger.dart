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

  double get remaining => _taka(_paisa(fee) - _paisa(covered));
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

class PayableMonth {
  final YearMonth month;
  final double fee;
  final double remaining;
  final bool isFuture;

  const PayableMonth({
    required this.month,
    required this.fee,
    required this.remaining,
    required this.isFuture,
  });
}

// Amounts stay in integer paisa until the ledger is returned.
int _paisa(double amount) => (amount * 100).round();
double _taka(int paisa) => paisa / 100;

class _MonthBalance {
  final int fee;
  int covered = 0;

  _MonthBalance(this.fee);

  int allocate(int available) {
    final taken = math.min(available, fee - covered);
    covered += taken;
    return taken;
  }
}

class FeeLedger {
  static StudentLedger compute(
    Student s,
    List<Payment> payments, {
    required YearMonth asOf,
  }) {
    final ordered = payments.toList()
      ..sort((a, b) {
        final byDate = a.paidOn.compareTo(b.paidOn);
        return byDate == 0 ? a.createdAt.compareTo(b.createdAt) : byDate;
      });
    var horizon = asOf;
    for (final payment in ordered) {
      if (payment.forMonths.isNotEmpty &&
          payment.forMonths.last.isAfter(horizon)) {
        horizon = payment.forMonths.last;
      }
    }
    final balances = {
      for (final month in YearMonth.range(s.startMonth, horizon))
        if (!s.isInactiveIn(month))
          month: _MonthBalance(_paisa(s.feeFor(month))),
    };
    final due = [
      for (final entry in balances.entries)
        if (!entry.key.isAfter(asOf)) entry.value,
    ];
    var oldest = 0;
    var advance = 0;
    for (final payment in ordered) {
      var left = _paisa(payment.tuitionAmount);
      for (final month in payment.forMonths) {
        if (left == 0) break;
        left -= balances[month]?.allocate(left) ?? 0;
      }
      while (left > 0 && oldest < due.length) {
        final balance = due[oldest];
        left -= balance.allocate(left);
        if (balance.covered == balance.fee) oldest++;
      }
      advance += left;
    }

    for (final entry in balances.entries) {
      if (entry.key.isAfter(asOf)) advance += entry.value.covered;
    }
    var outstanding = 0;
    final months = <MonthLedger>[];
    for (final month in YearMonth.range(s.startMonth, asOf)) {
      final balance = balances[month];
      if (balance == null) {
        months.add(
          MonthLedger(
            month: month,
            fee: 0,
            covered: 0,
            status: MonthStatus.notBillable,
          ),
        );
        continue;
      }
      final fee = balance.fee;
      final covered = balance.covered;
      outstanding += fee - covered;
      final status = switch (covered) {
        _ when covered >= fee => MonthStatus.paid,
        > 0 => MonthStatus.partial,
        _ => MonthStatus.unpaid,
      };
      months.add(
        MonthLedger(
          month: month,
          fee: _taka(fee),
          covered: _taka(covered),
          status: status,
        ),
      );
    }
    return StudentLedger(
      months: months,
      outstanding: _taka(outstanding),
      advanceCredit: _taka(advance),
    );
  }

  static List<MonthLedger> coverageEntriesOf(
    Student s,
    List<Payment> before,
    Payment p, {
    required YearMonth asOf,
  }) {
    final lastTicked = p.forMonths.lastOrNull;
    final horizon = lastTicked != null && lastTicked.isAfter(asOf)
        ? lastTicked
        : asOf;
    final previous = compute(s, before, asOf: horizon).months;
    final updated = compute(s, [...before, p], asOf: horizon).months;
    return [
      for (var i = 0; i < updated.length; i++)
        if (updated[i].covered > previous[i].covered) updated[i],
    ];
  }

  static List<YearMonth> coverageOf(
    Student s,
    List<Payment> before,
    Payment p, {
    required YearMonth asOf,
  }) => coverageEntriesOf(
    s,
    before,
    p,
    asOf: asOf,
  ).map((entry) => entry.month).toList();
}
