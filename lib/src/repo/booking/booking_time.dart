/// Reading the booking API's `+07:00` date-times.
///
/// Two readings, never mixed:
/// - [wall]: the clock-face time at the clinic, for display. It ignores the
///   device's time zone, so a phone set to another zone still shows the
///   appointment at the clinic's hour.
/// - [instant]: the absolute moment (UTC), for countdowns and comparisons
///   against [BookingClock.now].
abstract final class BookingTime {
  static final _wallPattern =
      RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?');

  /// Clinic clock-face time as a naive [DateTime], e.g. `08:00` for
  /// `2026-12-15T08:00:00+07:00` on any device. Also reads `yyyy-MM-dd`.
  static DateTime? wall(String? value) {
    if (value == null) return null;
    final m = _wallPattern.firstMatch(value);
    if (m == null) return null;
    int part(int i) => int.parse(m.group(i) ?? '0');
    return DateTime(part(1), part(2), part(3), part(4), part(5), part(6));
  }

  /// The absolute moment, in UTC.
  static DateTime? instant(String? value) {
    if (value == null) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  /// `yyyy-MM-dd` for the `from` query parameter.
  static String apiDate(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }
}

/// Device clock corrected by the server's `serverTime`, so the hold
/// countdown and "can still cancel" never trust a phone set to the wrong
/// time (plan rule 7). Synced from every response that carries
/// `serverTime`.
class BookingClock {
  BookingClock({DateTime Function()? deviceNow})
      : _deviceNow = deviceNow ?? DateTime.now;

  final DateTime Function() _deviceNow;
  Duration _offset = Duration.zero;

  /// Server time minus device time at the last sync.
  Duration get offset => _offset;

  void sync(String? serverTime) {
    final server = BookingTime.instant(serverTime);
    if (server == null) return;
    _offset = server.difference(_deviceNow().toUtc());
  }

  /// Current server time, in UTC.
  DateTime now() => _deviceNow().toUtc().add(_offset);

  /// Time left until [deadline] (a `+07:00` string), never negative;
  /// null when [deadline] is null or unreadable.
  Duration? remainingUntil(String? deadline) {
    final end = BookingTime.instant(deadline);
    if (end == null) return null;
    final left = end.difference(now());
    return left.isNegative ? Duration.zero : left;
  }
}
