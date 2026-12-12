import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rent/app.dart';
import 'package:rent/core/theme.dart';
import 'package:rent/features/coaching/coaching_screen.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:rent/features/coaching/widgets/stat_tile.dart';
import 'package:rent/features/coaching/widgets/student_search_field.dart';
import 'package:rent/features/dashboard/main_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openDashboard(WidgetTester tester) async {
  await tester.pumpWidget(const RentApp());
  await tester.pumpAndSettle();
  await tap(tester, find.widgetWithText(NavigationDestination, 'Coaching'));
  await tap(tester, find.widgetWithText(Tab, 'Dashboard'));
}

Finder stat(String label, String value) => find.descendant(
  of: find.widgetWithText(StatTile, label),
  matching: find.text(value),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dashboardTabNotifier.value = 0;
  });

  testWidgets('dashboard directs users to Batches when empty', (tester) async {
    await openDashboard(tester);
    expect(find.text('Add a batch in the Batches tab'), findsOneWidget);
  });

  testWidgets('dashboard automatically displays the only batch', (
    tester,
  ) async {
    final controller = CoachingController();
    await controller.load();
    await controller.addBatch(
      Batch(
        id: '',
        name: 'Evening',
        classGrade: '',
        session: '',
        schedule: '',
        notes: '',
        defaultMonthlyFee: 500,
        createdAt: DateTime(2025),
      ),
    );
    await openDashboard(tester);
    expect(find.text('Evening'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'All 0'), findsOneWidget);
  });

  testWidgets('filters monthly balances and opens a paid student’s history', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final month = YearMonth.fromDate(DateTime.now());
    final controller = CoachingController();
    await controller.load();
    final batch = await controller.addBatch(
      Batch(
        id: '',
        name: 'Morning',
        classGrade: '',
        session: '',
        schedule: '',
        notes: '',
        defaultMonthlyFee: 800,
        createdAt: DateTime(2025),
      ),
    );
    for (final name in ['Sam', 'Robin']) {
      final student = await controller.addStudent(
        Student(
          id: '',
          batchId: batch.id,
          name: name,
          rollId: name == 'Sam' ? 'A17' : 'B28',
          guardianName: '',
          phone: name == 'Sam' ? '5550102' : '5550103',
          notes: '',
          startMonth: month,
          feeHistory: [FeeChange(fromMonth: month, amount: 800)],
          inactivePeriods: [],
          createdAt: DateTime(2025),
        ),
      );
      if (name == 'Sam') {
        await controller.recordPayment(
          studentId: student.id,
          tuitionAmount: 800,
          paidOn: DateTime(month.year, month.month),
        );
      }
    }

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const CoachingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(Tab, 'Dashboard'));
    await tap(tester, find.byKey(const Key('batch-picker-card')));
    await tap(tester, find.byKey(Key('batch-option-${batch.id}')));
    final search = find.descendant(
      of: find.byType(StudentSearchField),
      matching: find.byType(TextField),
    );
    for (final query in ['sA', 'a17', '0102']) {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Robin'), findsNothing);
    }
    await tap(tester, find.widgetWithText(ChoiceChip, 'Unpaid 1'));
    expect(find.text('No matching students'), findsOneWidget);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(find.text(month.label), findsOneWidget);
    expect(stat('Paid', '1'), findsOneWidget);
    expect(stat('Partial', '0'), findsOneWidget);
    expect(stat('Unpaid', '1'), findsOneWidget);
    expect(stat('Collected', '৳800'), findsOneWidget);
    expect(stat('Expected', '৳1,600'), findsOneWidget);
    expect(find.text('Sam'), findsNothing);
    expect(find.text('Robin'), findsOneWidget);

    await tap(tester, find.byTooltip('Previous month'));
    expect(find.text('Robin'), findsNothing);
    await tap(tester, find.widgetWithText(ChoiceChip, 'All 2'));
    await tester.drag(
      find.widgetWithText(ChoiceChip, 'All 2'),
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    expect(find.text('Not billable'), findsNWidgets(2));
    expect(stat('Paid', '0'), findsOneWidget);
    expect(stat('Partial', '0'), findsOneWidget);
    expect(stat('Unpaid', '0'), findsOneWidget);
    expect(find.textContaining('Outstanding today: ৳800'), findsOneWidget);
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('Batches'));
    await tap(tester, find.widgetWithText(Tab, 'Dashboard'));
    await tap(tester, find.text('Sam'));

    expect(find.text('Outstanding: ৳0'), findsOneWidget);
    expect(find.text('Advance credit: ৳0'), findsOneWidget);
    await tap(tester, find.text('CF-00001'));
    expect(find.text('Coaching Receipt'), findsOneWidget);
    await tap(tester, find.text('Close'));

    await tap(tester, find.byTooltip('Payment actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Cancel'));
    expect(find.text('CF-00001'), findsOneWidget);
    await tap(tester, find.byTooltip('Payment actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(find.text('CF-00001'), findsNothing);
    expect(find.text('Outstanding: ৳800'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(stat('Paid', '0'), findsOneWidget);
    expect(stat('Partial', '0'), findsOneWidget);
    expect(stat('Unpaid', '2'), findsOneWidget);

    final emptyBatch = await controller.addBatch(
      batch.copyWith(id: '', name: 'Afternoon'),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('batch-picker-card')));
    await tap(tester, find.byKey(Key('batch-option-${emptyBatch.id}')));
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    await controller.deleteBatch(emptyBatch.id);
    await tester.pumpAndSettle();
    expect(find.text('missing'), findsNothing);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('Robin'), findsOneWidget);
  });
}
