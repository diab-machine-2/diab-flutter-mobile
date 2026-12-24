import 'package:flutter/material.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/benefit/benefit_booking_quota_gate.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

/// Opens a booking covered by the user's bundle, from Home or from an item of
/// the bundle page.
///
/// Checks the quota first so a user without bookings left is told right away
/// instead of after picking specialty, clinic and time.
///
/// [itemArguments]: the bundle item's own route arguments. Only the old flow
/// takes them: its `specialtyId` / `clinicId` are Docosan ids, which the new
/// booking system does not know.
///
// TODO(BE): voucher and quota (feedback doc, rows 35-37). Until then these
// bookings pay like any other one (decided 2026-12-23) and are not counted
// against the bundle.
Future<void> openBenefitBooking(
  BuildContext context, {
  required String bookingType,
  bool showViewBenefits = true,
  Map<String, dynamic> itemArguments = const {},
}) async {
  final atClinic = bookingType == Const.BENEFIT_BOOKING_AT_CLINIC;
  final allowed = await BenefitBookingQuotaGate.ensure(context,
      atClinic: atClinic, showViewBenefits: showViewBenefits);
  if (!allowed || !context.mounted) return;
  if (isBookingV2Enabled()) {
    Navigator.pushNamed(context, NavigatorName.booking_v2, arguments: {
      'mode': atClinic ? BookingMode.offline : BookingMode.online,
    });
    return;
  }
  Navigator.pushNamed(context, NavigatorName.benefit_page,
      arguments: {'bookingType': bookingType, ...itemArguments});
}
