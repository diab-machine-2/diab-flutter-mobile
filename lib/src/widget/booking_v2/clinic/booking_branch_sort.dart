import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';

/// A point on the map, in degrees.
class BookingLatLng {
  const BookingLatLng(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// What asking for a branch's times said. The clinic list gives no next free
/// time both when a branch is full and when its schedule could not be read,
/// so such a branch is asked again before it is called full.
enum BookingBranchSchedule { checking, free, full, failed }

/// A branch as HF2b lists it: with its distance when the user's position is
/// known, and whether it can be picked (2d: temporarily closed or no free
/// slot in 30 days = greyed out with its reason).
class BookingBranchItem {
  const BookingBranchItem(this.branch, {this.distanceKm, this.schedule});

  final BookingBranch branch;
  final double? distanceKm;

  /// Null: not asked.
  final BookingBranchSchedule? schedule;

  bool get isSelectable =>
      !branch.isTemporarilyClosed &&
      (branch.nextAvailableAt != null ||
          schedule == BookingBranchSchedule.free);
}

/// HF2b order (2g "Chi nhánh gần bạn"):
/// - with a position: open branches nearest first, branches without
///   coordinates after them, greyed-out branches last;
/// - without one: the server's order, greyed-out branches last.
///
/// Distance is computed on the phone. The position is never sent to the
/// server nor saved (HF1b proposal: "không lưu vị trí người dùng").
List<BookingBranchItem> sortBranchesNearby(
  List<BookingBranch> branches, {
  BookingLatLng? from,
  Map<String, BookingBranchSchedule> schedules = const {},
}) {
  final items = [
    for (final b in branches)
      BookingBranchItem(
        b,
        distanceKm: from != null && b.hasLocation
            ? distanceKm(from, BookingLatLng(b.latitude!, b.longitude!))
            : null,
        schedule: schedules[b.id],
      ),
  ];
  int rank(BookingBranchItem i) =>
      !i.isSelectable ? 2 : (i.distanceKm == null ? 1 : 0);
  // List.sort is not stable: tie-break on the server index.
  final index = {for (var i = 0; i < items.length; i++) items[i]: i};
  items.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final da = a.distanceKm, db = b.distanceKm;
    if (da != null && db != null && da != db) return da.compareTo(db);
    return index[a]!.compareTo(index[b]!);
  });
  return items;
}

/// Great-circle distance (haversine), in km.
double distanceKm(BookingLatLng a, BookingLatLng b) {
  const earthRadiusKm = 6371.0;
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusKm * math.asin(math.min(1.0, math.sqrt(h)));
}

/// The user's position for "Gần bạn", kept in memory for the app session
/// only. Asks the OS permission (HF1b) the first time it is called and
/// gives null on refusal, disabled location or timeout: the user then picks
/// a branch by hand and the flow goes on (2h). Unlike the old booking's
/// `determinePosition`, nothing is written to preferences.
abstract final class BookingLocation {
  static BookingLatLng? _last;

  /// The OS prompt is shown at most once per app session: someone who
  /// declined is not asked again on every visit to HF2.
  static bool _asked = false;

  static BookingLatLng? get last => _last;

  static Future<BookingLatLng?> current({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return _last;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && !_asked) {
        _asked = true;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: timeout,
        );
      } on TimeoutException {
        // Weak GPS indoors: the last fix is close enough to sort branches.
        position = await Geolocator.getLastKnownPosition();
      }
      if (position == null) return _last;
      return _last = BookingLatLng(position.latitude, position.longitude);
    } catch (_) {
      return _last;
    }
  }
}
