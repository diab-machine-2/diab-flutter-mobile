import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_branch_sort.dart';

const _soon = '2026-12-17T08:00:00+07:00';

BookingBranch _branch(String id,
        {double? lat, double? lng, String? status, String? next = _soon}) =>
    BookingBranch(
      id: id,
      latitude: lat,
      longitude: lng,
      status: status,
      nextAvailableAt: next,
    );

void main() {
  // District 1, HCMC.
  const me = BookingLatLng(10.7769, 106.7009);

  final branches = [
    _branch('far', lat: 10.7380, lng: 106.7220), // District 7, ~5 km
    _branch('closed',
        lat: 10.7770, lng: 106.7010, status: 'temporarily_closed'),
    _branch('no-coords'),
    _branch('full', lat: 10.7771, lng: 106.7011, next: null),
    _branch('near', lat: 10.7800, lng: 106.7050), // ~0.6 km
  ];

  test('2g: nearest first, no coordinates next, greyed out last', () {
    final sorted = sortBranchesNearby(branches, from: me);
    final ids = sorted.map((i) => i.branch.id).toList();
    expect(ids, ['near', 'far', 'no-coords', 'closed', 'full']);
  });

  test('without a position: server order, greyed out last', () {
    final ids = sortBranchesNearby(branches).map((i) => i.branch.id).toList();
    expect(ids, ['far', 'no-coords', 'near', 'closed', 'full']);
    expect(sortBranchesNearby(branches).first.distanceKm, isNull);
  });

  test('2d: closed or fully booked branches cannot be picked', () {
    final items = {
      for (final i in sortBranchesNearby(branches)) i.branch.id: i.isSelectable
    };
    expect(items['closed'], isFalse);
    expect(items['full'], isFalse);
    expect(items['far'], isTrue);
  });

  test('haversine is about right', () {
    // District 1 → Tân Sơn Nhất airport ≈ 7 km.
    final km = distanceKm(me, const BookingLatLng(10.8188, 106.6519));
    expect(km, closeTo(7.1, 0.6));
  });
}
