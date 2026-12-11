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
}
