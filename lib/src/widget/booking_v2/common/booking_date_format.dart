import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

/// Dates as the booking screens write them. Every [DateTime] here is clinic
/// wall time ([BookingTime.wall]); `locale` is a language code (`vi`, `en`).

/// "Thứ Năm" / "Thursday".
String bookingWeekday(DateTime date, String locale) {
  // Loads the symbols at once, and does nothing when they already are.
  // Without it any locale but en_US throws outside a localized MaterialApp.
  initializeDateFormatting();
  final verified = Intl.verifiedLocale(locale, DateFormat.localeExists,
      onFailure: (_) => 'en');
  return DateFormat.EEEE(verified).format(date);
}

/// "07/2026".
String bookingMonthYear(DateTime date) => '${_two(date.month)}/${date.year}';

/// "Thứ Năm, 16/07/2026".
String bookingFullDate(DateTime date, String locale) =>
    '${bookingWeekday(date, locale)}, '
    '${_two(date.day)}/${bookingMonthYear(date)}';

/// "13:30 – 14:00" from the API's `startAt` / `endAt`. Only the start when
/// the end is missing or unreadable, empty without a start.
String bookingTimeRange(String? startAt, String? endAt) {
  final start = BookingTime.wall(startAt);
  if (start == null) return '';
  final end = BookingTime.wall(endAt);
  return end == null ? _hour(start) : '${_hour(start)} – ${_hour(end)}';
}

String _hour(DateTime time) => '${_two(time.hour)}:${_two(time.minute)}';

String _two(int value) => value.toString().padLeft(2, '0');

/// "T5" / "CN" in Vietnamese, "Thu" elsewhere.
String bookingShortWeekday(DateTime date, String locale) {
  if (locale == 'vi') {
    return date.weekday == DateTime.sunday ? 'CN' : 'T${date.weekday + 1}';
  }
  initializeDateFormatting();
  final verified = Intl.verifiedLocale(locale, DateFormat.localeExists,
      onFailure: (_) => 'en');
  return DateFormat.E(verified).format(date);
}

/// "16/07".
String bookingDayMonth(DateTime date) => '${_two(date.day)}/${_two(date.month)}';

/// "T5 16/07".
String bookingShortDate(DateTime date, String locale) =>
    '${bookingShortWeekday(date, locale)} ${bookingDayMonth(date)}';

/// "13:30" from a wall time.
String bookingHour(DateTime time) => _hour(time);

/// "13:30, T5 16/07" from an API date-time; empty when unreadable.
String bookingHourAndDate(String? at, String locale) {
  final time = BookingTime.wall(at);
  if (time == null) return '';
  return '${_hour(time)}, ${bookingShortDate(time, locale)}';
}

/// "500.000đ", as the booking screens write prices.
String bookingPrice(int amount) =>
    '${NumberFormat('#,##0', 'vi').format(amount)}đ';
