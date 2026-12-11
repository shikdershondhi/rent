import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/coaching/data/coaching_repository.dart';

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => message;
}

class BackupSummary {
  final int batches;
  final int students;
  final int payments;
  final int rentInvoices;
  final DateTime exportedAt;

  const BackupSummary({
    required this.batches,
    required this.students,
    required this.payments,
    required this.rentInvoices,
    required this.exportedAt,
  });
}

/// Full-app backup of every SharedPreferences key.
///
/// File format: {"app":"rent","backupVersion":1,"exportedAt":ISO8601,
/// "prefs":{key:{"type":"int|double|bool|string|stringList","value":...}}}
class BackupService {
  static const _appId = 'rent';
  static const _version = 1;
  static const _coachingDbKey = 'coaching_db_v1';
  static const _rentHistoryKey = 'rent_history_v1';
  static const _damaged = BackupException('Backup file is damaged.');

  static Future<String> buildBackupJson({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = <String, Object>{};
    for (final key in prefs.getKeys()) {
      final value = prefs.get(key);
      final String type;
      if (value is bool) {
        type = 'bool';
      } else if (value is int) {
        type = 'int';
      } else if (value is double) {
        type = 'double';
      } else if (value is String) {
        type = 'string';
      } else if (value is List) {
        type = 'stringList';
      } else {
        continue;
      }
      entries[key] = {'type': type, 'value': value};
    }
    return jsonEncode({
      'app': _appId,
      'backupVersion': _version,
      'exportedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'prefs': entries,
    });
  }

  /// Validates the whole file; throws [BackupException] on any problem.
  static BackupSummary parseAndValidate(String json) {
    final Object? root;
    try {
      root = jsonDecode(json);
    } catch (_) {
      throw _damaged;
    }
    if (root is! Map<String, dynamic>) throw _damaged;
    if (root['app'] != _appId) {
      throw const BackupException('Not a Rent app backup.');
    }
    final version = root['backupVersion'];
    if (version is! int) throw _damaged;
    if (version > _version) {
      throw const BackupException(
          'This backup was made by a newer app version.');
    }
    final exportedRaw = root['exportedAt'];
    final prefs = root['prefs'];
    if (exportedRaw is! String || prefs is! Map<String, dynamic>) {
      throw _damaged;
    }
    final exportedAt = DateTime.tryParse(exportedRaw);
    if (exportedAt == null) throw _damaged;

    for (final entry in prefs.values) {
      if (entry is! Map<String, dynamic> || !_valueMatchesType(entry)) {
        throw _damaged;
      }
    }

    var batches = 0, students = 0, payments = 0, rentInvoices = 0;
    final db = prefs[_coachingDbKey];
    if (db is Map) {
      final raw = db['value'];
      if (raw is! String) throw _damaged;
      try {
        validateCoachingDb(raw);
      } catch (_) {
        throw _damaged;
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      batches = (decoded['batches'] as List).length;
      students = (decoded['students'] as List).length;
      payments = (decoded['payments'] as List).length;
    }
    final history = prefs[_rentHistoryKey];
    if (history is Map && history['value'] is List) {
      rentInvoices = (history['value'] as List).length;
    }
    return BackupSummary(
      batches: batches,
      students: students,
      payments: payments,
      rentInvoices: rentInvoices,
      exportedAt: exportedAt,
    );
  }

  static bool _valueMatchesType(Map<String, dynamic> entry) {
    final value = entry['value'];
    switch (entry['type']) {
      case 'int':
        return value is int;
      case 'double':
        return value is num;
      case 'bool':
        return value is bool;
      case 'string':
        return value is String;
      case 'stringList':
        return value is List && value.every((e) => e is String);
      default:
        return false;
    }
  }

  /// Replaces ALL stored data with the backup. Validates before clearing.
  /// If clearing or any write fails, the previous data is written back.
  static Future<void> restore(String json) async {
    parseAndValidate(json);
    final prefs = await SharedPreferences.getInstance();
    final snapshot = await buildBackupJson();
    try {
      await writeAll(prefs, json);
    } catch (_) {
      try {
        await writeAll(prefs, snapshot);
      } catch (_) {
        throw const BackupException(
          'Restore failed and previous data could not be fully recovered.',
        );
      }
      throw const BackupException(
          'Restore failed. Your previous data was kept.');
    }
  }

  /// Clears prefs then writes every key of a validated backup.
  /// Throws if any prefs call fails or returns false.
  @visibleForTesting
  static Future<void> writeAll(SharedPreferences prefs, String json) async {
    final prefsMap = (jsonDecode(json) as Map<String, dynamic>)['prefs']
        as Map<String, dynamic>;
    Future<void> ok(Future<bool> write) async {
      if (!await write) throw StateError('prefs write failed');
    }

    await ok(prefs.clear());
    for (final e in prefsMap.entries) {
      final type = e.value['type'] as String;
      final value = e.value['value'];
      switch (type) {
        case 'int':
          await ok(prefs.setInt(e.key, value as int));
        case 'double':
          await ok(prefs.setDouble(e.key, (value as num).toDouble()));
        case 'bool':
          await ok(prefs.setBool(e.key, value as bool));
        case 'string':
          await ok(prefs.setString(e.key, value as String));
        case 'stringList':
          await ok(prefs.setStringList(e.key, (value as List).cast<String>()));
      }
    }
  }

  /// Opens the system save dialog. Returns false if the user cancelled.
  static Future<bool> exportToFile() async {
    final now = DateTime.now();
    final json = await buildBackupJson(now: now);
    String two(int n) => n.toString().padLeft(2, '0');
    final name =
        'rent_backup_${now.year}-${two(now.month)}-${two(now.day)}.json';
    final path = await FilePicker.saveFile(
      dialogTitle: 'Save backup',
      fileName: name,
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: Uint8List.fromList(utf8.encode(json)),
    );
    return path != null;
  }

  /// Opens the system file picker. Returns file content, or null if cancelled.
  static Future<String?> pickBackupFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final bytes = result.files.single.bytes;
    if (bytes == null) throw _damaged;
    try {
      return utf8.decode(bytes);
    } catch (_) {
      throw _damaged;
    }
  }
}
