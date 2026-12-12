import 'package:flutter_test/flutter_test.dart';
import 'package:rent/features/coaching/domain/fee_ledger.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';

const jan = YearMonth(2026, 1);
const feb = YearMonth(2026, 2);
const mar = YearMonth(2026, 3);

Student student({
  YearMonth start = jan,
  double fee = 1000,
  List<FeeChange> changes = const [],
  List<InactivePeriod> inactive = const [],
}) => Student(
  id: 's',
  batchId: 'b',
  name: 'Example',
  rollId: '',
  guardianName: '',
  phone: '',
  notes: '',
  startMonth: start,
  feeHistory: [
    FeeChange(fromMonth: start, amount: fee),
    ...changes,
  ],
  inactivePeriods: inactive,
  createdAt: DateTime(2026),
);

Payment payment(
  double tuition, {
  int month = 1,
  List<ChargeLine> extras = const [],
}) => Payment(
  id: 'p$month',
  invoiceId: 'i$month',
  studentId: 's',
  paidOn: DateTime(2026, month),
  tuitionAmount: tuition,
  extras: extras,
  note: '',
  coverageSnapshot: '',
  createdAt: DateTime(2026, month),
);

void main() {
  test('no payments leaves three unpaid months', () {
    final ledger = FeeLedger.compute(student(), [], asOf: mar);
    expect(ledger.months.map((m) => m.month), [jan, feb, mar]);
    expect(
      ledger.months.map((m) => m.status),
      everyElement(MonthStatus.unpaid),
    );
    expect(ledger.outstanding, 3000);
    expect(ledger.advanceCredit, 0);
    expect(ledger.monthOf(mar.next()), isNull);
  });

  test('tuition fills oldest month first then partially covers February', () {
    final ledger = FeeLedger.compute(student(), [payment(1500)], asOf: mar);
    expect(ledger.months.map((m) => m.status), [
      MonthStatus.paid,
      MonthStatus.partial,
      MonthStatus.unpaid,
    ]);
    expect(ledger.monthOf(feb)!.covered, 500);
    expect(ledger.outstanding, 1500);
  });

  test('excess tuition becomes advance credit', () {
    final ledger = FeeLedger.compute(student(), [payment(4000)], asOf: mar);
    expect(ledger.months.map((m) => m.status), everyElement(MonthStatus.paid));
    expect(ledger.advanceCredit, 1000);
    expect(ledger.outstanding, 0);
  });

  test('May payment applies to March ledger', () {
    final ledger = FeeLedger.compute(student(), [
      payment(1000, month: 5),
    ], asOf: mar);
    expect(ledger.monthOf(jan)!.status, MonthStatus.paid);
    expect(ledger.outstanding, 2000);
  });

  test('March fee change leaves earlier fees intact', () {
    final s = student(changes: [const FeeChange(fromMonth: mar, amount: 1200)]);
    final ledger = FeeLedger.compute(s, [payment(2000)], asOf: mar);
    expect(ledger.months.map((m) => m.status), [
      MonthStatus.paid,
      MonthStatus.paid,
      MonthStatus.unpaid,
    ]);
    expect(ledger.monthOf(mar)!.fee, 1200);
    expect(ledger.outstanding, 1200);
  });

  test('closed inactive period keeps February visible with zero fee', () {
    final s = student(
      inactive: [const InactivePeriod(from: feb, to: feb)],
    );
    final ledger = FeeLedger.compute(s, [], asOf: mar);
    final entry = ledger.monthOf(feb)!;
    expect(entry.status, MonthStatus.notBillable);
    expect(entry.fee, 0);
    expect(entry.covered, 0);
    expect(ledger.outstanding, 2000);
  });

  test('open inactive period starting in March skips March', () {
    final ledger = FeeLedger.compute(
      student(inactive: [const InactivePeriod(from: mar)]),
      [],
      asOf: mar,
    );
    expect(ledger.monthOf(mar)!.status, MonthStatus.notBillable);
    expect(ledger.outstanding, 2000);
  });

  test('pre-enrollment tuition stays in credit', () {
    final ledger = FeeLedger.compute(student(start: const YearMonth(2026, 6)), [
      payment(500),
    ], asOf: mar);
    expect(ledger.months, isEmpty);
    expect(ledger.outstanding, 0);
    expect(ledger.advanceCredit, 500);
  });

  test('zero-fee months are paid', () {
    final ledger = FeeLedger.compute(student(fee: 0), [], asOf: mar);
    expect(ledger.months.map((m) => m.status), everyElement(MonthStatus.paid));
    expect(ledger.outstanding, 0);
  });

  test('extras never cover tuition', () {
    final p = payment(
      0,
      extras: [const ChargeLine(label: 'Materials', amount: 300)],
    );
    expect(FeeLedger.compute(student(), [p], asOf: mar).outstanding, 3000);
  });

  test('second payment increases coverage for February and March', () {
    expect(
      FeeLedger.coverageOf(
        student(),
        [payment(1500)],
        payment(700, month: 2),
        asOf: mar,
      ),
      [feb, mar],
    );
  });

  test('coverage skips inactive months and stops at the as-of month', () {
    final s = student(
      inactive: [const InactivePeriod(from: feb, to: feb)],
    );
    expect(FeeLedger.coverageOf(s, [], payment(3000), asOf: mar), [jan, mar]);
    expect(
      FeeLedger.coverageOf(
        s,
        [payment(3000)],
        payment(700, month: 2),
        asOf: mar,
      ),
      isEmpty,
    );
  });

  test('decimal fees settle exactly without phantom credit or partials', () {
    final ledger = FeeLedger.compute(student(fee: 333.33), [
      payment(999.99),
    ], asOf: mar);
    expect(ledger.months.map((m) => m.status), everyElement(MonthStatus.paid));
    expect(ledger.outstanding, 0);
    expect(ledger.advanceCredit, 0);
    final small = FeeLedger.compute(student(fee: 0.29), [
      payment(0.87),
    ], asOf: mar);
    expect(small.months.map((m) => m.status), everyElement(MonthStatus.paid));
    expect(small.outstanding, 0);
    expect(small.advanceCredit, 0);
  });

  test('ticked month is paid before older dues', () {
    final ledger = FeeLedger.compute(student(), [
      payment(1000).copyWith(forMonths: [mar]),
    ], asOf: mar);
    expect(ledger.months.map((m) => m.status), [
      MonthStatus.unpaid,
      MonthStatus.unpaid,
      MonthStatus.paid,
    ]);
    expect(ledger.outstanding, 2000);
  });

  test('leftover after ticked months goes FIFO', () {
    final ledger = FeeLedger.compute(student(), [
      payment(1500).copyWith(forMonths: [feb]),
    ], asOf: mar);
    expect(ledger.months.map((m) => m.status), [
      MonthStatus.partial,
      MonthStatus.paid,
      MonthStatus.unpaid,
    ]);
    expect(ledger.monthOf(jan)!.covered, 500);
  });

  test('ticked month already covered flows to oldest unpaid', () {
    final first = payment(
      1000,
    ).copyWith(id: 'first', paidOn: DateTime(2026, 1, 5), forMonths: [feb]);
    final second = first.copyWith(id: 'second', paidOn: DateTime(2026, 1, 6));
    final ledger = FeeLedger.compute(student(), [second, first], asOf: mar);
    expect(ledger.months.map((m) => m.status), [
      MonthStatus.paid,
      MonthStatus.paid,
      MonthStatus.unpaid,
    ]);
  });

  test('payments allocate in paidOn then createdAt order', () {
    final late = payment(1000).copyWith(
      paidOn: DateTime(2026, 1, 6),
      createdAt: DateTime(2026, 1, 8),
      forMonths: [feb, mar],
    );
    final early = late.copyWith(id: 'early', forMonths: [feb]);
    for (final first in [
      early.copyWith(
        paidOn: DateTime(2026, 1, 5),
        createdAt: DateTime(2026, 1, 9),
      ),
      early.copyWith(createdAt: DateTime(2026, 1, 7)),
    ]) {
      final ledger = FeeLedger.compute(student(), [late, first], asOf: mar);
      expect(ledger.months.map((m) => m.status), [
        MonthStatus.unpaid,
        MonthStatus.paid,
        MonthStatus.paid,
      ]);
    }
  });

  test('future ticked month is reserved advance', () {
    const may = YearMonth(2026, 5);
    final payments = [
      payment(1000).copyWith(forMonths: [may]),
    ];
    final march = FeeLedger.compute(student(), payments, asOf: mar);
    expect(march.months.map((m) => m.month), [jan, feb, mar]);
    expect(march.months.map((m) => m.status), everyElement(MonthStatus.unpaid));
    expect(march.outstanding, 3000);
    expect(march.advanceCredit, 1000);
    final matured = FeeLedger.compute(student(), payments, asOf: may);
    expect(matured.monthOf(may)!.status, MonthStatus.paid);
    expect(matured.advanceCredit, 0);
  });

  test('ticked inactive or pre-start month is skipped', () {
    final s = student(
      inactive: [const InactivePeriod(from: feb, to: feb)],
    );
    for (final month in [jan.previous(), feb]) {
      final ledger = FeeLedger.compute(s, [
        payment(1000).copyWith(forMonths: [month]),
      ], asOf: mar);
      expect(ledger.monthOf(jan)!.status, MonthStatus.paid);
      expect(ledger.monthOf(feb)!.status, MonthStatus.notBillable);
    }
  });

  test('coverageOf includes future ticked months', () {
    final apr = mar.next();
    expect(
      FeeLedger.coverageOf(
        student(),
        [],
        payment(1000).copyWith(forMonths: [apr]),
        asOf: mar,
      ),
      [apr],
    );
  });
}
