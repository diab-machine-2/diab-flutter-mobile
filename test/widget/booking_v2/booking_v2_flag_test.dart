import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

void main() {
  test('dev always opens the new flow', () {
    expect(bookingV2EnabledIn('dev', remoteFlag: () => false), isTrue);
  });

  test('staging and production follow Remote Config', () {
    for (final env in ['staging', 'product']) {
      for (final on in [true, false]) {
        expect(bookingV2EnabledIn(env, remoteFlag: () => on), on, reason: env);
      }
    }
  });
}
