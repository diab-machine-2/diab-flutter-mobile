/// The latest value Home shows on a KPI card, handed to that KPI's dashboard
/// so both agree: the dashboard opens on a period that contains the reading,
/// and still shows the reading when the selected period is empty.
class LastReading {
  /// Key in the route arguments.
  static const String argKey = 'lastReading';

  /// Widest period of the KPI dashboards: 4 = 90 days.
  static const int widestPeriod = 4;

  /// Days covered by periodFilterType 1..4.
  static const List<int> _periodDays = [7, 14, 30, 90];

  /// Already formatted for display, e.g. "8,2" or "128/82".
  final String value;
  final String unit;

  /// Measured time in seconds since epoch; null when the server sent none.
  final int? measuredAt;

  const LastReading({required this.value, required this.unit, this.measuredAt});

  /// Route arguments of a KPI card. Plain JSON types only: Home stores them in
  /// its on-disk cache with the rest of the card.
  Map<String, dynamic> toArgs() => {
        argKey: {'value': value, 'unit': unit, 'measuredAt': measuredAt},
      };

  static LastReading? fromArgs(Object? args) {
    final json = args is Map ? args[argKey] : null;
    if (json is! Map || json['value'] is! String) return null;
    return LastReading(
      value: json['value'] as String,
      unit: json['unit']?.toString() ?? '',
      measuredAt: (json['measuredAt'] as num?)?.toInt(),
    );
  }

  DateTime? get date => (measuredAt ?? 0) > 0
      ? DateTime.fromMillisecondsSinceEpoch(measuredAt! * 1000)
      : null;

  /// [current] when it already contains this reading, otherwise the smallest
  /// period that does. A reading older than 90 days gives the widest one.
  int periodFrom(int current, {DateTime? now}) {
    final at = date;
    if (at == null) return current;
    final age = (now ?? DateTime.now()).difference(at);
    final index = _periodDays.indexWhere((days) => age <= Duration(days: days));
    final needed = index < 0 ? widestPeriod : index + 1;
    return needed > current ? needed : current;
  }
}
