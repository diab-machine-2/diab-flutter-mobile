import 'package:flutter/material.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/benefit/benefit_booking_quota_gate.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

/// Opens a booking covered by the user's bundle, from Home or from an item of
/// the bundle page.
///
/// The new flow asks the server itself whether the bundle pays for what the
/// user picks (HF5). Without a use left the user books and pays as usual, so
/// nothing is checked here. The old flow is checked first.
///
/// [itemArguments]: the bundle item's own route arguments. Only the old flow
/// takes them: its `specialtyId` / `clinicId` are Docosan ids, which the new
/// booking system does not know. The new flow takes [bookingSpecialtyId] and
/// then skips "Nhu cầu khám".
Future<void> openBenefitBooking(
  BuildContext context, {
  required String bookingType,
  bool showViewBenefits = true,
  Map<String, dynamic> itemArguments = const {},
  String? bookingSpecialtyId,
}) async {
  final atClinic = bookingType == Const.BENEFIT_BOOKING_AT_CLINIC;
  if (isBookingV2Enabled()) {
    Navigator.pushNamed(context, NavigatorName.booking_v2, arguments: {
      'mode': atClinic ? BookingMode.offline : BookingMode.online,
      if (bookingSpecialtyId != null) 'specialtyId': bookingSpecialtyId,
    });
    return;
  }
  final allowed = await BenefitBookingQuotaGate.ensure(context,
      atClinic: atClinic, showViewBenefits: showViewBenefits);
  if (!allowed || !context.mounted) return;
  Navigator.pushNamed(context, NavigatorName.benefit_page,
      arguments: {'bookingType': bookingType, ...itemArguments});
}
