class Batch {
  final String id;
  final String name;
  final String classGrade;
  final String session;
  final String schedule;
  final String notes;
  final double defaultMonthlyFee;
  final DateTime createdAt;

  const Batch({
    required this.id,
    required this.name,
    required this.classGrade,
    required this.session,
    required this.schedule,
    required this.notes,
    required this.defaultMonthlyFee,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'classGrade': classGrade,
        'session': session,
        'schedule': schedule,
        'notes': notes,
        'defaultMonthlyFee': defaultMonthlyFee,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Batch.fromJson(Map<String, dynamic> json) => Batch(
        id: json['id'] as String,
        name: json['name'] as String,
        classGrade: json['classGrade'] as String,
        session: json['session'] as String,
        schedule: json['schedule'] as String,
        notes: json['notes'] as String,
        defaultMonthlyFee: (json['defaultMonthlyFee'] as num).toDouble(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  Batch copyWith({
    String? id,
    String? name,
    String? classGrade,
    String? session,
    String? schedule,
    String? notes,
    double? defaultMonthlyFee,
    DateTime? createdAt,
  }) =>
      Batch(
        id: id ?? this.id,
        name: name ?? this.name,
        classGrade: classGrade ?? this.classGrade,
        session: session ?? this.session,
        schedule: schedule ?? this.schedule,
        notes: notes ?? this.notes,
        defaultMonthlyFee: defaultMonthlyFee ?? this.defaultMonthlyFee,
        createdAt: createdAt ?? this.createdAt,
      );
}
