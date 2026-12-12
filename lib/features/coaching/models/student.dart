import 'year_month.dart';

class FeeChange {
  final YearMonth fromMonth;
  final double amount;

  const FeeChange({
    required this.fromMonth,
    required this.amount,
  });

  Map<String, dynamic> toJson() => {
        'fromMonth': fromMonth.key,
        'amount': amount,
      };

  factory FeeChange.fromJson(Map<String, dynamic> json) => FeeChange(
        fromMonth: YearMonth.parse(json['fromMonth'] as String),
        amount: (json['amount'] as num).toDouble(),
      );
}

class InactivePeriod {
  final YearMonth from;
  final YearMonth? to;

  const InactivePeriod({
    required this.from,
    this.to,
  });

  Map<String, dynamic> toJson() => {
        'from': from.key,
        'to': to?.key,
      };

  factory InactivePeriod.fromJson(Map<String, dynamic> json) => InactivePeriod(
        from: YearMonth.parse(json['from'] as String),
        to: json['to'] == null ? null : YearMonth.parse(json['to'] as String),
      );
}

class Student {
  final String id;
  final String batchId;
  final String name;
  final String rollId;
  final String guardianName;
  final String phone;
  final String notes;
  final YearMonth startMonth;
  final List<FeeChange> feeHistory;
  final List<InactivePeriod> inactivePeriods;
  final DateTime createdAt;

  Student({
    required this.id,
    required this.batchId,
    required this.name,
    required this.rollId,
    required this.guardianName,
    required this.phone,
    required this.notes,
    required this.startMonth,
    required List<FeeChange> feeHistory,
    required List<InactivePeriod> inactivePeriods,
    required this.createdAt,
  })  : feeHistory = List.unmodifiable(feeHistory),
        inactivePeriods = List.unmodifiable(inactivePeriods) {
    if (feeHistory.isEmpty) {
      throw ArgumentError.value(
          feeHistory, 'feeHistory', 'Must contain an initial fee');
    }
  }

  bool get isActive => !inactivePeriods.any((period) => period.to == null);

  double feeFor(YearMonth month) {
    FeeChange? effective;
    for (final fee in feeHistory) {
      if (!fee.fromMonth.isAfter(month) &&
          (effective == null || !fee.fromMonth.isBefore(effective.fromMonth))) {
        effective = fee;
      }
    }
    return (effective ?? feeHistory.first).amount;
  }

  bool isInactiveIn(YearMonth month) => inactivePeriods.any((period) =>
      !month.isBefore(period.from) && !(period.to?.isBefore(month) ?? false));

  Map<String, dynamic> toJson() => {
        'id': id,
        'batchId': batchId,
        'name': name,
        'rollId': rollId,
        'guardianName': guardianName,
        'phone': phone,
        'notes': notes,
        'startMonth': startMonth.key,
        'feeHistory': feeHistory.map((item) => item.toJson()).toList(),
        'inactivePeriods':
            inactivePeriods.map((item) => item.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Student.fromJson(Map<String, dynamic> json) => Student(
        id: json['id'] as String,
        batchId: json['batchId'] as String,
        name: json['name'] as String,
        rollId: json['rollId'] as String,
        guardianName: json['guardianName'] as String,
        phone: json['phone'] as String,
        notes: json['notes'] as String,
        startMonth: YearMonth.parse(json['startMonth'] as String),
        feeHistory: (json['feeHistory'] as List)
            .map((item) => FeeChange.fromJson(item as Map<String, dynamic>))
            .toList(),
        inactivePeriods: (json['inactivePeriods'] as List)
            .map(
                (item) => InactivePeriod.fromJson(item as Map<String, dynamic>))
            .toList(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  Student copyWith({
    String? id,
    String? batchId,
    String? name,
    String? rollId,
    String? guardianName,
    String? phone,
    String? notes,
    YearMonth? startMonth,
    List<FeeChange>? feeHistory,
    List<InactivePeriod>? inactivePeriods,
    DateTime? createdAt,
  }) =>
      Student(
        id: id ?? this.id,
        batchId: batchId ?? this.batchId,
        name: name ?? this.name,
        rollId: rollId ?? this.rollId,
        guardianName: guardianName ?? this.guardianName,
        phone: phone ?? this.phone,
        notes: notes ?? this.notes,
        startMonth: startMonth ?? this.startMonth,
        feeHistory: feeHistory ?? this.feeHistory,
        inactivePeriods: inactivePeriods ?? this.inactivePeriods,
        createdAt: createdAt ?? this.createdAt,
      );
}
