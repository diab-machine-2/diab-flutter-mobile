import 'package:flutter/material.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/model/response/booking_check_response.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/benefit/benefit_booking_quota_gate.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

/// Opens a booking covered by the user's bundle, from Home or from an item of
/// the bundle page.
///
/// Checks the quota first so a user without bookings left is told right away
/// instead of after picking specialty, clinic and time. The new flow opens at
/// once and is checked while its first screen loads ([_openBookingV2]).
///
/// [itemArguments]: the bundle item's own route arguments. Only the old flow
/// takes them: its `specialtyId` / `clinicId` are Docosan ids, which the new
/// booking system does not know. The new flow finds the item's need by
/// [specialtyNames] and then skips "Nhu cầu khám".
///
// TODO(BE): voucher and quota (feedback doc, rows 35-37). Until then these
// bookings pay like any other one (decided 2026-12-23) and are not counted
// against the bundle.
Future<void> openBenefitBooking(
  BuildContext context, {
  required String bookingType,
  bool showViewBenefits = true,
  Map<String, dynamic> itemArguments = const {},
  List<String> specialtyNames = const [],
}) async {
  final atClinic = bookingType == Const.BENEFIT_BOOKING_AT_CLINIC;
  if (isBookingV2Enabled()) {
    return _openBookingV2(context,
        atClinic: atClinic,
        showViewBenefits: showViewBenefits,
        specialtyNames: specialtyNames);
  }
  final allowed = await BenefitBookingQuotaGate.ensure(context,
      atClinic: atClinic, showViewBenefits: showViewBenefits);
  if (!allowed || !context.mounted) return;
  Navigator.pushNamed(context, NavigatorName.benefit_page,
      arguments: {'bookingType': bookingType, ...itemArguments});
}

/// How long the quota check may hold the new flow. Past it the user goes on,
/// as with any other failure to get an answer.
const _quotaCheckWait = Duration(seconds: 5);

/// Opens the new flow without waiting for the quota check. The flow stays on
/// its first screen until the check answers (`entryCheck`), so nothing entered
/// is ever lost; a user without quota comes back here and is told why.
Future<void> _openBookingV2(
  BuildContext context, {
  required bool atClinic,
  required bool showViewBenefits,
  required List<String> specialtyNames,
}) async {
  final blocking = BenefitBookingQuotaGate.blockingCheck(
          AppRepository.benefitBookingMode(atClinic))
      .timeout(_quotaCheckWait, onTimeout: () => null)
      .catchError((_) => null as BookingCheckData?);
  final navigator = Navigator.of(context);
  final origin = ModalRoute.of(context);
  var open = true;
  navigator.pushNamed(NavigatorName.booking_v2, arguments: {
    'mode': atClinic ? BookingMode.offline : BookingMode.online,
    if (specialtyNames.isNotEmpty) 'specialtyNames': specialtyNames,
    'entryCheck': blocking.then((blocked) => blocked == null),
  }).whenComplete(() => open = false);

  final blocked = await blocking;
  // Already left the flow: nothing to say.
  if (blocked == null || !open || !context.mounted) return;
  navigator.popUntil((route) => route == origin || route.isFirst);
  await BenefitQuotaDialog.show(context,
      check: blocked, showViewBenefits: showViewBenefits);
}
