import 'dart:async';

import 'package:flutter/material.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_branch_map.dart';

/// Tests have no web view: the branch map is an empty box here.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  bookingMapView =
      (uri, {required onReady, required onFailed}) => const SizedBox.expand();
  await testMain();
}
