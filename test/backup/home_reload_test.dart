import 'package:flutter_test/flutter_test.dart';
import 'package:rent/core/backup/backup_service.dart';
import 'package:rent/features/home/home_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('restore of backup without rent keys leaves controller empty', () async {
    SharedPreferences.setMockInitialValues({
      'rent_history_v1': ['Invoice ID: RN-00001\nsummary'],
      'rent_draft_v1_name': 'Draft Name',
      'rent_draft_v1_rent': '500',
    });
    final controller = HomeController();
    await controller.loadHistory();
    expect(controller.history, hasLength(1));
    expect(controller.lastInvoiceId, 'RN-00001');
    expect(controller.nameController.text, 'Draft Name');

    final backup = '{"app":"rent","backupVersion":1,'
        '"exportedAt":"2026-01-02T00:00:00.000Z","prefs":'
        '{"theme_mode":{"type":"string","value":"dark"}}}';
    await BackupService.restore(backup);
    await controller.reloadFromStorage();

    expect(controller.history, isEmpty);
    expect(controller.lastInvoiceId, isNull);
    expect(controller.nameController.text, '');
    expect(controller.rentController.text, '0');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('rent_history_v1'), isFalse);
  });

  HomeController withAutosave() {
    final c = HomeController();
    // Mirrors BillForm: every controller change triggers saveDraft().
    for (final t in [c.nameController, c.rentController, c.noticeController]) {
      t.addListener(c.saveDraft);
    }
    return c;
  }

  String backupWith(String prefsJson) => '{"app":"rent","backupVersion":1,'
      '"exportedAt":"2026-01-02T00:00:00.000Z","prefs":$prefsJson}';

  test('reload does not let autosave overwrite a restored draft', () async {
    SharedPreferences.setMockInitialValues({'old': 'x'});
    final controller = withAutosave();
    await BackupService.restore(
        backupWith('{"rent_draft_v1_name":{"type":"string","value":"Tenant A"},'
            '"rent_draft_v1_rent":{"type":"string","value":"900"}}'));
    await controller.reloadFromStorage();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('rent_draft_v1_name'), 'Tenant A');
    expect(prefs.getString('rent_draft_v1_rent'), '900');
    expect(controller.nameController.text, 'Tenant A');
  });

  test('reload without a draft writes no draft keys', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = withAutosave();
    controller.nameController.text = 'stale';
    await Future<void>.delayed(const Duration(milliseconds: 50));
    SharedPreferences.setMockInitialValues({});
    SharedPreferences.resetStatic();
    await BackupService.restore(backupWith('{}'));
    await controller.reloadFromStorage();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getKeys().where((k) => k.startsWith('rent_draft_v1')), isEmpty);
    expect(controller.nameController.text, '');
  });
}
