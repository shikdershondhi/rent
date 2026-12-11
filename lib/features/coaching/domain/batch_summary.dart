import '../models/student.dart';
import 'fee_ledger.dart';

class StudentMonthRow {
  final Student student;
  final MonthStatus status;
  final double fee;
  final double covered;
  final double outstandingToday;

  const StudentMonthRow({
    required this.student,
    required this.status,
    required this.fee,
    required this.covered,
    required this.outstandingToday,
  });
}

class BatchMonthSummary {
  final List<StudentMonthRow> rows;

  BatchMonthSummary(List<StudentMonthRow> rows)
      : rows = List.unmodifiable(rows);

  int _count(MonthStatus status) =>
      rows.where((row) => row.status == status).length;
  int get paid => _count(MonthStatus.paid);
  int get partial => _count(MonthStatus.partial);
  int get unpaid => _count(MonthStatus.unpaid);
  double get expected => rows.fold(0.0, (sum, row) => sum + row.fee);
  double get collected => rows.fold(0.0, (sum, row) => sum + row.covered);
}
