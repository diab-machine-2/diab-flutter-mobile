import 'package:flutter/foundation.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/firebase_remote_config.dart';

/// Whether entry points open the new DiaB booking flow instead of the old one.
/// A variable so tests can set it without Firebase.
bool Function() isBookingV2Enabled = () => bookingV2EnabledIn(
      AppSettings.environment,
      remoteFlag: () => FirebaseRemoteSetting.instance.bookingV2Enabled,
    );

/// Always on the dev server, which is where the new flow is tested (decided
/// 2026-12-23). Elsewhere Remote Config `BOOKING_V2_ENABLED` decides, so a
/// release can ship before staging and production have `App/BookingApp`.
@visibleForTesting
bool bookingV2EnabledIn(String environment,
        {required bool Function() remoteFlag}) =>
    environment == 'dev' || remoteFlag();
