import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';

void main() {
  final created = DateTime.utc(2026, 1, 2, 12);
  final january = YearMonth(2026, 1);
  final april = YearMonth(2026, 4);

  test('calendar months have canonical keys, labels and value equality', () {
    final march = YearMonth.parse('2026-03');
    expect(march.next().key, '2026-04');
    expect(march.label, 'March 2026');
    expect({march}.contains(YearMonth.fromDate(DateTime(2026, 3, 31))), isTrue);
    expect(YearMonth(2026, 12).next(), YearMonth(2027, 1));
    expect(january.previous(), YearMonth(2025, 12));
    for (final key in ['2026-13', '2026-00', '2026-3', 'bad']) {
      expect(() => YearMonth.parse(key), throwsFormatException);
    }
  });

  test('month range includes both endpoints across a year boundary', () {
    final from = YearMonth(2026, 11);
    final to = YearMonth(2027, 2);
    expect(YearMonth.range(from, to).map((m) => m.key), [
      '2026-11',
      '2026-12',
      '2027-01',
      '2027-02',
    ]);
    expect(YearMonth.range(to, from), isEmpty);
  });

  Map<String, dynamic> wire(Map<String, dynamic> map) =>
      jsonDecode(jsonEncode(map)) as Map<String, dynamic>;

  test('batch survives JSON storage and can be copied', () {
    final batch = Batch(
      id: 'b',
      name: 'Batch A',
      classGrade: '9',
      session: '2026',
      schedule: 'Monday',
      defaultMonthlyFee: 1000,
      notes: '',
      createdAt: created,
    );
    expect(Batch.fromJson(wire(batch.toJson())).toJson(), batch.toJson());
    expect(batch.copyWith(name: 'Batch B').toJson(), {
      ...batch.toJson(),
      'name': 'Batch B',
    });
  });

  test('student uses effective fees and inclusive inactive periods', () {
    final student = Student(
      id: 's',
      batchId: 'b',
      name: 'Student A',
      rollId: '1',
      guardianName: '',
      phone: '0000000000',
      notes: '',
      startMonth: january,
      feeHistory: [
        FeeChange(fromMonth: january, amount: 1000),
        FeeChange(fromMonth: april, amount: 1200),
      ],
      inactivePeriods: [
        InactivePeriod(from: january, to: january.next()),
        InactivePeriod(from: april, to: null),
      ],
      createdAt: created,
    );
    expect(student.feeFor(january.previous()), 1000);
    expect(student.feeFor(april.previous()), 1000);
    expect(student.feeFor(april), 1200);
    expect(student.feeFor(YearMonth(2026, 9)), 1200);
    expect(student.isActive, isFalse);
    expect(student.isInactiveIn(january.next()), isTrue);
    expect(student.isInactiveIn(april.previous()), isFalse);
    expect(student.isInactiveIn(april.next()), isTrue);
    expect(student.copyWith(inactivePeriods: []).isActive, isTrue);
    expect(() => student.copyWith(feeHistory: []), throwsArgumentError);
    expect(Student.fromJson(wire(student.toJson())).toJson(), student.toJson());
  });

  test(
    'payment preserves its receipt, date and separate charges through JSON',
    () {
      final payment = Payment(
        id: 'p',
        studentId: 's',
        invoiceId: '1',
        paidOn: DateTime(2026, 2, 2, 13),
        tuitionAmount: 1000,
        extras: [ChargeLine(label: 'Books', amount: 35)],
        note: '',
        coverageSnapshot: 'January 2026',
        createdAt: created,
      );
      expect(payment.total, 1035);
      expect(payment.paidOn, DateTime(2026, 2, 2));
      expect(payment.copyWith(extras: []).total, 1000);
      expect(
        Payment.fromJson(wire(payment.toJson())).toJson(),
        payment.toJson(),
      );
    },
  );

  test('selected months are immutable, canonical and optional in JSON', () {
    final input = [april, january, april];
    final payment = Payment(
      id: 'p',
      studentId: 's',
      invoiceId: '1',
      paidOn: created,
      tuitionAmount: 1000,
      extras: [],
      note: '',
      coverageSnapshot: '',
      createdAt: created,
      forMonths: input,
    );
    input.clear();
    expect(payment.forMonths, [january, april]);
    expect(() => payment.forMonths.clear(), throwsUnsupportedError);
    final json = wire(payment.toJson());
    expect(json['forMonths'], ['2026-01', '2026-04']);
    expect(Payment.fromJson(json).forMonths, [january, april]);
    expect(payment.copyWith().forMonths, [january, april]);
    expect(payment.copyWith(forMonths: [april]).forMonths, [april]);
    json.remove('forMonths');
    expect(Payment.fromJson(json).forMonths, isEmpty);
  });
}
