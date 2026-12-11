import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rent/core/backup/backup_service.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

String _buildDb() {
  Batch batch(String id) => Batch(
      id: id,
      name: 'Batch $id',
      classGrade: '',
      session: '',
      schedule: '',
      notes: '',
      defaultMonthlyFee: 100,
      createdAt: DateTime.utc(2026));
  Student student(String id) => Student(
      id: id,
      batchId: 'b1',
      name: 'Student $id',
      rollId: '',
      guardianName: '',
      phone: '',
      notes: '',
      startMonth: const YearMonth(2026, 1),
      feeHistory: const [FeeChange(fromMonth: YearMonth(2026, 1), amount: 100)],
      inactivePeriods: const [],
      createdAt: DateTime.utc(2026));
  return jsonEncode({
    'schemaVersion': 1,
    'batches': [batch('b1'), batch('b2')],
    'students': [student('s1'), student('s2'), student('s3')],
    'payments': [
      Payment(
          id: 'p1',
          invoiceId: 'CF-00001',
          studentId: 's1',
          paidOn: DateTime.utc(2026, 1, 5),
          tuitionAmount: 100,
          extras: const [],
          note: '',
          coverageSnapshot: '',
          createdAt: DateTime.utc(2026, 1, 5)),
    ],
    'invoiceCounter': 1,
  });
}

final _db = _buildDb();

Map<String, Object> _sample() => {
      's': 'text',
      'i': 7,
      'd': 2.5,
      'w': 3.0,
      'b': true,
      'l': <String>['a', 'b'],
      'coaching_db_v1': _db,
      'rent_history_v1': <String>['x', 'y'],
    };

/// In-memory store whose write of [failKey] returns false.
class _FailingStore extends InMemorySharedPreferencesStore {
  _FailingStore(Map<String, Object> data, this.failKey) : super.withData(data);
  final String failKey;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == failKey) return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  test('build then restore round-trips every key and type', () async {
    SharedPreferences.setMockInitialValues(_sample());
    final json =
        await BackupService.buildBackupJson(now: DateTime.utc(2026, 1, 2));

    SharedPreferences.setMockInitialValues({'theme_mode': 'x'});
    await BackupService.restore(json);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('theme_mode'), isFalse);
    expect(prefs.getString('s'), 'text');
    expect(prefs.getInt('i'), 7);
    expect(prefs.getDouble('d'), 2.5);
    expect(prefs.getDouble('w'), 3.0);
    expect(prefs.getBool('b'), true);
    expect(prefs.getStringList('l'), ['a', 'b']);
    expect(prefs.getString('coaching_db_v1'), _db);
    expect(prefs.getStringList('rent_history_v1'), ['x', 'y']);
    expect(prefs.getKeys().length, _sample().length);
  });

  test('parseAndValidate returns summary counts', () async {
    SharedPreferences.setMockInitialValues(_sample());
    final json =
        await BackupService.buildBackupJson(now: DateTime.utc(2026, 1, 2));
    final s = BackupService.parseAndValidate(json);
    expect(s.batches, 2);
    expect(s.students, 3);
    expect(s.payments, 1);
    expect(s.rentInvoices, 2);
    expect(s.exportedAt.toUtc(), DateTime.utc(2026, 1, 2));
  });

  test('summary counts are 0 when coaching/rent keys are absent', () async {
    SharedPreferences.setMockInitialValues({'s': 'v'});
    final s =
        BackupService.parseAndValidate(await BackupService.buildBackupJson());
    expect([s.batches, s.students, s.payments, s.rentInvoices], [0, 0, 0, 0]);
  });

  test('wrong app is rejected', () {
    expect(
      () => BackupService.parseAndValidate('{"app":"other"}'),
      throwsA(isA<BackupException>()
          .having((e) => e.message, 'message', 'Not a Rent app backup.')),
    );
  });

  test('newer version rejected and prefs unchanged by restore', () async {
    SharedPreferences.setMockInitialValues({'keep': 'me'});
    final json = jsonEncode({
      'app': 'rent',
      'backupVersion': 2,
      'exportedAt': '2026-01-02T00:00:00.000Z',
      'prefs': <String, Object>{},
    });
    await expectLater(
      BackupService.restore(json),
      throwsA(isA<BackupException>().having((e) => e.message, 'message',
          'This backup was made by a newer app version.')),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('keep'), 'me');
  });

  test('bad JSON is damaged', () {
    expect(
      () => BackupService.parseAndValidate('{bad'),
      throwsA(isA<BackupException>()
          .having((e) => e.message, 'message', 'Backup file is damaged.')),
    );
  });

  test('unknown type or mismatched value is damaged; prefs untouched',
      () async {
    SharedPreferences.setMockInitialValues({'keep': 'me'});
    for (final entry in [
      {'type': 'blob', 'value': 'x'},
      {'type': 'int', 'value': 'not-int'},
      {
        'type': 'stringList',
        'value': [1, 2]
      },
      {'type': 'bool', 'value': 1},
    ]) {
      final json = jsonEncode({
        'app': 'rent',
        'backupVersion': 1,
        'exportedAt': '2026-01-02T00:00:00.000Z',
        'prefs': {'k': entry},
      });
      await expectLater(
        BackupService.restore(json),
        throwsA(isA<BackupException>()
            .having((e) => e.message, 'message', 'Backup file is damaged.')),
      );
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('keep'), 'me');
  });

  test('failed write rolls back to previous data and reports it', () async {
    SharedPreferences.setMockInitialValues({'a': 'one', 'n': 5});
    final backup = jsonEncode({
      'app': 'rent',
      'backupVersion': 1,
      'exportedAt': '2026-01-02T00:00:00.000Z',
      'prefs': {
        'ok': {'type': 'string', 'value': 'new'},
        'bad': {'type': 'string', 'value': 'x'},
      },
    });
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance =
        _FailingStore({'flutter.a': 'one', 'flutter.n': 5}, 'flutter.bad');
    await expectLater(
      BackupService.restore(backup),
      throwsA(isA<BackupException>().having((e) => e.message, 'message',
          'Restore failed. Your previous data was kept.')),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('a'), 'one');
    expect(prefs.getInt('n'), 5);
    expect(prefs.containsKey('ok'), isFalse);
  });

  test('undecodable coaching database is damaged; prefs untouched', () async {
    SharedPreferences.setMockInitialValues({'keep': 'me'});
    for (final stored in [
      '{not json',
      '{"schemaVersion":1,"batches":[],"students":[{}],"payments":[],'
          '"invoiceCounter":0}',
      '{"batches":[],"students":[],"payments":[]}',
    ]) {
      final json = jsonEncode({
        'app': 'rent',
        'backupVersion': 1,
        'exportedAt': '2026-01-02T00:00:00.000Z',
        'prefs': {
          'coaching_db_v1': {'type': 'string', 'value': stored},
        },
      });
      await expectLater(
        BackupService.restore(json),
        throwsA(isA<BackupException>()
            .having((e) => e.message, 'message', 'Backup file is damaged.')),
      );
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'keep'});
    expect(prefs.getString('keep'), 'me');
  });
}
