import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/model/response/booking_check_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/benefit/benefit_booking_entry.dart';
import 'package:medical/src/widget/benefit/benefit_booking_quota_gate.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

import '../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  final flag = isBookingV2Enabled;
  final check = BenefitBookingQuotaGate.fetchCheck;
  tearDown(() {
    isBookingV2Enabled = flag;
    BenefitBookingQuotaGate.fetchCheck = check;
  });

  /// Opens a booking and returns the route pushed, null when none was.
  Future<RouteSettings?> open(
    WidgetTester tester,
    String bookingType, {
    bool allowed = true,
    String? bookingSpecialtyId,
  }) async {
    BenefitBookingQuotaGate.fetchCheck = (mode) async => ApiResult.success(
            data: BookingCheckResponse.fromJson(<String, dynamic>{
          'meta': {'success': true},
          'data': {'mode': mode, 'allowed': allowed},
        }));
    RouteSettings? opened;
    await pumpLocalized(
      tester,
      builder: BotToastInit(),
      onGenerateRoute: (settings) {
        opened = settings;
        return MaterialPageRoute(builder: (_) => const SizedBox());
      },
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => openBenefitBooking(context,
              bookingType: bookingType,
              itemArguments: const {'clinicId': 816, 'itemId': 'item-1'},
              bookingSpecialtyId: bookingSpecialtyId),
          child: const Text('open'),
        ),
      ),
    );
    opened = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets('flag on: at a clinic opens the new clinic flow', (tester) async {
    isBookingV2Enabled = () => true;
    final route = await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC);
    expect(route?.name, NavigatorName.booking_v2);
    // No Docosan ids: the new system does not know them.
    expect(route?.arguments, {'mode': BookingMode.offline});
  });

  testWidgets('flag on: telemedicine opens the new online flow',
      (tester) async {
    isBookingV2Enabled = () => true;
    final route = await open(tester, Const.BENEFIT_BOOKING_TELEMEDICINE);
    expect(route?.name, NavigatorName.booking_v2);
    expect(route?.arguments, {'mode': BookingMode.online});
  });

  testWidgets('ID-45: the need of the benefit goes along', (tester) async {
    isBookingV2Enabled = () => true;
    final route = await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC,
        bookingSpecialtyId: 'sp-1');
    expect((route?.arguments as Map)['specialtyId'], 'sp-1');
  });

  testWidgets('ID-58: flag on, no use left still opens the flow',
      (tester) async {
    isBookingV2Enabled = () => true;
    final route =
        await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC, allowed: false);
    expect(route?.name, NavigatorName.booking_v2);
    expect(find.byType(BenefitQuotaDialog), findsNothing);
  });

  testWidgets('flag off: no use left is told before the old flow',
      (tester) async {
    isBookingV2Enabled = () => false;
    final route =
        await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC, allowed: false);
    expect(route, isNull);
    expect(find.byType(BenefitQuotaDialog), findsOneWidget);
  });

  testWidgets('flag off: the old flow with the item\'s arguments',
      (tester) async {
    isBookingV2Enabled = () => false;
    final route = await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC);
    expect(route?.name, NavigatorName.benefit_page);
    expect(route?.arguments, {
      'bookingType': Const.BENEFIT_BOOKING_AT_CLINIC,
      'clinicId': 816,
      'itemId': 'item-1',
    });
  });
}
