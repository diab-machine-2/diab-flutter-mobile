import 'package:flutter/material.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';

import '../booking_v2_flow_page.dart';

/// "Đặt lịch mới" / "Đặt lịch khám": a new flow from HF1. It never reuses
/// the data of a cancelled appointment (RS7).
Future<void> openNewBooking(
  BuildContext context, {
  required BookingMode mode,
  required BookingRepository repository,
}) =>
    Navigator.of(context, rootNavigator: true)
        .push(bookingFlowRoute(mode, repository: repository));
