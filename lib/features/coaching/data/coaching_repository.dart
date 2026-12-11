import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/batch.dart';
import '../models/payment.dart';
import '../models/student.dart';

class CoachingException implements Exception {
  final String message;
  const CoachingException(this.message);

  @override
  String toString() => message;
}

class _Database {
  final List<Batch> batches;
  final List<Student> students;
  final List<Payment> payments;
  int invoiceCounter;

  _Database(this.batches, this.students, this.payments, this.invoiceCounter);
  _Database.empty([int counter = 0]) : this([], [], [], counter);

  _Database copy() =>
      _Database([...batches], [...students], [...payments], invoiceCounter);

  factory _Database.decode(String stored) {
    final json = jsonDecode(stored) as Map<String, dynamic>;
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Unsupported coaching database version.');
    }
    List<T> read<T>(String key, T Function(Map<String, dynamic>) parse) =>
        (json[key] as List).cast<Map<String, dynamic>>().map(parse).toList();
    return _Database(
        read('batches', Batch.fromJson),
        read('students', Student.fromJson),
        read('payments', Payment.fromJson),
        json['invoiceCounter'] as int);
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': 1,
        'batches': batches,
        'students': students,
        'payments': payments,
        'invoiceCounter': invoiceCounter,
      };
}

/// Fully decodes a stored coaching database; throws if it is unreadable.
void validateCoachingDb(String stored) {
  _Database.decode(stored);
}

class CoachingRepository {
  static const storageKey = 'coaching_db_v1';
  static const corruptKeyPrefix = 'coaching_db_v1_corrupt_';
  static const loadFailedMessage =
      'Coaching data could not be loaded. Restore a backup to continue.';
  static const legacyCounterKey = 'coaching_invoice_counter_v1';
  final _random = Random();
  _Database _db = _Database.empty();
  bool _loaded = false;
  bool _loadFailed = false;
  String? _backedUpRaw;
  Future<void> _pending = Future.value();

  List<Batch> get batches => List.unmodifiable(_db.batches);
  List<Student> get students => List.unmodifiable(_db.students);
  List<Payment> get payments => List.unmodifiable(_db.payments);
  int get invoiceCounter => _db.invoiceCounter;
  bool get loadFailed => _loadFailed;

  List<Student> studentsIn(String batchId) =>
      _db.students.where((s) => s.batchId == batchId).toList();
  List<Payment> paymentsOf(String studentId) =>
      _db.payments.where((p) => p.studentId == studentId).toList();

  String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> load() => _enqueue(() async {
        await _read(await SharedPreferences.getInstance());
      });

  Future<void> _read(SharedPreferences prefs) async {
    final stored = prefs.get(storageKey);
    try {
      _db = stored == null
          ? _Database.empty(prefs.getInt(legacyCounterKey) ?? 0)
          : _Database.decode(stored as String);
      _loadFailed = false;
    } catch (_) {
      _db = _Database.empty();
      _loadFailed = true;
      final raw = stored.toString();
      if (_backedUpRaw != raw) {
        final key = '$corruptKeyPrefix${DateTime.now().millisecondsSinceEpoch}';
        await prefs.setString(key, raw);
        _backedUpRaw = raw;
      }
    }
    _loaded = true;
  }

  Future<T> _mutate<T>(T Function(_Database) change) => _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        if (!_loaded) await _read(prefs);
        if (_loadFailed) throw const CoachingException(loadFailedMessage);
        final draft = _db.copy();
        final result = change(draft);
        if (!await prefs.setString(storageKey, jsonEncode(draft))) {
          throw const CoachingException('Could not save coaching data.');
        }
        _db = draft;
        return result;
      });

  void _checkBatchName(_Database db, Batch batch, {String? exceptId}) {
    final name = batch.name.trim().toLowerCase();
    if (db.batches
        .any((b) => b.id != exceptId && b.name.trim().toLowerCase() == name)) {
      throw const CoachingException('A batch with this name already exists.');
    }
  }

  int _requireIndex(int index, String entity) {
    if (index < 0) throw CoachingException('$entity not found.');
    return index;
  }

  String _idForAdd(String id, Iterable<String> existing) {
    if (id.isEmpty) return newId();
    if (existing.contains(id))
      throw const CoachingException('ID already exists.');
    return id;
  }

  Future<Batch> addBatch(Batch batch) => _mutate((db) {
        _checkBatchName(db, batch);
        final stored = batch.copyWith(
            id: _idForAdd(batch.id, db.batches.map((b) => b.id)));
        db.batches.add(stored);
        return stored;
      });

  Future<void> updateBatch(Batch batch) => _mutate((db) {
        final index = _requireIndex(
            db.batches.indexWhere((b) => b.id == batch.id), 'Batch');
        _checkBatchName(db, batch, exceptId: batch.id);
        db.batches[index] = batch;
      });

  Future<void> deleteBatch(String id) => _mutate((db) {
        final n = db.students.where((s) => s.batchId == id).length;
        if (n > 0)
          throw CoachingException('Remove or move the $n students first.');
        db.batches.removeWhere((b) => b.id == id);
      });

  Future<Student> addStudent(Student student) => _mutate((db) {
        _requireIndex(
            db.batches.indexWhere((b) => b.id == student.batchId), 'Batch');
        final stored = student.copyWith(
            id: _idForAdd(student.id, db.students.map((s) => s.id)));
        db.students.add(stored);
        return stored;
      });

  Future<void> updateStudent(Student student) => _mutate((db) {
        _requireIndex(
            db.batches.indexWhere((b) => b.id == student.batchId), 'Batch');
        final index = _requireIndex(
            db.students.indexWhere((s) => s.id == student.id), 'Student');
        db.students[index] = student;
      });

  Future<void> deleteStudent(String id) => _mutate((db) {
        if (db.payments.any((p) => p.studentId == id)) {
          throw const CoachingException(
              'This student has payments. Mark them inactive instead.');
        }
        db.students.removeWhere((s) => s.id == id);
      });

  void _validatePayment(_Database db, Payment payment) {
    if (payment.tuitionAmount < 0 ||
        payment.extras.any((line) => line.amount < 0)) {
      throw const CoachingException('Amounts cannot be negative.');
    }
    _requireIndex(
        db.students.indexWhere((s) => s.id == payment.studentId), 'Student');
  }

  Future<Payment> addPayment(Payment payment) => _mutate((db) {
        _validatePayment(db, payment);
        final id = _idForAdd(payment.id, db.payments.map((p) => p.id));
        db.invoiceCounter++;
        final stored = payment.copyWith(
            id: id,
            invoiceId: 'CF-${db.invoiceCounter.toString().padLeft(5, '0')}');
        db.payments.add(stored);
        return stored;
      });

  Future<Payment> updatePayment(Payment payment) => _mutate((db) {
        _validatePayment(db, payment);
        final index = _requireIndex(
            db.payments.indexWhere((p) => p.id == payment.id), 'Payment');
        return db.payments[index] =
            payment.copyWith(invoiceId: db.payments[index].invoiceId);
      });

  Future<void> deletePayment(String id) =>
      _mutate((db) => db.payments.removeWhere((p) => p.id == id));
}
