class YearMonth implements Comparable<YearMonth> {
  final int year;
  final int month;

  const YearMonth(this.year, this.month) : assert(month >= 1 && month <= 12);

  factory YearMonth.parse(String key) {
    if (!RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(key)) {
      throw FormatException('Expected YYYY-MM', key);
    }
    return YearMonth(
        int.parse(key.substring(0, 4)), int.parse(key.substring(5)));
  }

  factory YearMonth.fromDate(DateTime d) => YearMonth(d.year, d.month);

  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  static const _names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String get label => '${_names[month - 1]} $year';

  YearMonth next() =>
      month == 12 ? YearMonth(year + 1, 1) : YearMonth(year, month + 1);
  YearMonth previous() =>
      month == 1 ? YearMonth(year - 1, 12) : YearMonth(year, month - 1);

  @override
  int compareTo(YearMonth other) => year == other.year
      ? month.compareTo(other.month)
      : year.compareTo(other.year);

  bool isBefore(YearMonth other) => compareTo(other) < 0;
  bool isAfter(YearMonth other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is YearMonth && year == other.year && month == other.month;

  @override
  int get hashCode => Object.hash(year, month);

  static List<YearMonth> range(YearMonth from, YearMonth to) => [
        for (var month = from; !month.isAfter(to); month = month.next()) month,
      ];
}
