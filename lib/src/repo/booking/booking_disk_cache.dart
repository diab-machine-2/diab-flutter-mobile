import 'package:shared_preferences/shared_preferences.dart';

/// Disk copy of the few responses the app shows before the network answers
/// (bootstrap, first page of upcoming appointments). Holds raw JSON only.
abstract interface class BookingDiskCache {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  /// Drops every booking entry (logout: appointments are per account).
  Future<void> clear();
}

class SharedPrefsBookingDiskCache implements BookingDiskCache {
  static const _prefix = 'booking_v2.';

  @override
  Future<String?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_prefix$key');
  }

  @override
  Future<void> write(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$key', value);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}

/// In-memory stand-in for tests.
class MemoryBookingDiskCache implements BookingDiskCache {
  final Map<String, String> entries = {};

  @override
  Future<String?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String value) async => entries[key] = value;

  @override
  Future<void> clear() async => entries.clear();
}
