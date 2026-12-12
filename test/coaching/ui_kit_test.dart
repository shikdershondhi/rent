import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rent/features/coaching/domain/fee_ledger.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:rent/features/coaching/widgets/status_pill.dart';
import 'package:rent/features/coaching/widgets/student_search_field.dart';

void main() {
  test(
    'student query matches trimmed case-insensitive name, roll or phone substrings',
    () {
      const month = YearMonth(2025, 4);
      final student = Student(
        id: 's1',
        batchId: 'b1',
        name: 'Mina Roy',
        rollId: 'AB-17',
        guardianName: '',
        phone: '5550108',
        notes: '',
        startMonth: month,
        feeHistory: [const FeeChange(fromMonth: month, amount: 1000)],
        inactivePeriods: [],
        createdAt: DateTime(2025),
      );
      for (final query in ['  Na Ro  ', 'b-1', '501', '', '  ']) {
        expect(matchesStudentQuery(student, query), isTrue, reason: query);
      }
      expect(matchesStudentQuery(student, 'zzz'), isFalse);
    },
  );

  testWidgets('status pill displays every monthly status', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final status in MonthStatus.values) StatusPill(status),
            ],
          ),
        ),
      ),
    );
    for (final label in ['PAID', 'PARTIAL', 'UNPAID', 'NOT BILLABLE']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
