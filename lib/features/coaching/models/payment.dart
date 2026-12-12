import 'year_month.dart';

class ChargeLine {
  final String label;
  final double amount;

  const ChargeLine({required this.label, required this.amount});

  Map<String, dynamic> toJson() => {'label': label, 'amount': amount};

  factory ChargeLine.fromJson(Map<String, dynamic> json) => ChargeLine(
    label: json['label'] as String,
    amount: (json['amount'] as num).toDouble(),
  );
}

class Payment {
  final String id;
  final String studentId;
  final String invoiceId;
  final DateTime paidOn;
  final double tuitionAmount;
  final List<YearMonth> forMonths;
  final List<ChargeLine> extras;
  final String note;
  final String coverageSnapshot;
  final DateTime createdAt;

  Payment({
    required this.id,
    required this.studentId,
    required this.invoiceId,
    required DateTime paidOn,
    required this.tuitionAmount,
    List<YearMonth> forMonths = const [],
    required List<ChargeLine> extras,
    required this.note,
    required this.coverageSnapshot,
    required this.createdAt,
  }) : paidOn = DateTime(paidOn.year, paidOn.month, paidOn.day),
       forMonths = List.unmodifiable(forMonths.toSet().toList()..sort()),
       extras = List.unmodifiable(extras);

  double get total =>
      extras.fold(tuitionAmount, (sum, line) => sum + line.amount);

  Map<String, dynamic> toJson() => {
    'id': id,
    'studentId': studentId,
    'invoiceId': invoiceId,
    'paidOn': paidOn.toIso8601String().split('T').first,
    'tuitionAmount': tuitionAmount,
    if (forMonths.isNotEmpty)
      'forMonths': forMonths.map((month) => month.key).toList(),
    'extras': extras.map((item) => item.toJson()).toList(),
    'note': note,
    'coverageSnapshot': coverageSnapshot,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
    id: json['id'] as String,
    studentId: json['studentId'] as String,
    invoiceId: json['invoiceId'] as String,
    paidOn: DateTime.parse(json['paidOn'] as String),
    tuitionAmount: (json['tuitionAmount'] as num).toDouble(),
    forMonths:
        (json['forMonths'] as List?)
            ?.map((key) => YearMonth.parse(key as String))
            .toList() ??
        const [],
    extras: (json['extras'] as List)
        .map((item) => ChargeLine.fromJson(item as Map<String, dynamic>))
        .toList(),
    note: json['note'] as String,
    coverageSnapshot: json['coverageSnapshot'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  Payment copyWith({
    String? id,
    String? studentId,
    String? invoiceId,
    DateTime? paidOn,
    double? tuitionAmount,
    List<YearMonth>? forMonths,
    List<ChargeLine>? extras,
    String? note,
    String? coverageSnapshot,
    DateTime? createdAt,
  }) => Payment(
    id: id ?? this.id,
    studentId: studentId ?? this.studentId,
    invoiceId: invoiceId ?? this.invoiceId,
    paidOn: paidOn ?? this.paidOn,
    tuitionAmount: tuitionAmount ?? this.tuitionAmount,
    forMonths: forMonths ?? this.forMonths,
    extras: extras ?? this.extras,
    note: note ?? this.note,
    coverageSnapshot: coverageSnapshot ?? this.coverageSnapshot,
    createdAt: createdAt ?? this.createdAt,
  );
}
