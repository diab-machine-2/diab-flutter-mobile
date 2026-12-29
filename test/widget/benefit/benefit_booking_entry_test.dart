import 'dart:async';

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
    List<String> specialtyNames = const [],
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
              specialtyNames: specialtyNames),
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
    expect(route?.arguments,
        {'mode': BookingMode.offline, 'entryCheck': isA<Future<bool>>()});
  });

  testWidgets('flag on: telemedicine opens the new online flow',
      (tester) async {
    isBookingV2Enabled = () => true;
    final route = await open(tester, Const.BENEFIT_BOOKING_TELEMEDICINE);
    expect(route?.name, NavigatorName.booking_v2);
    expect(route?.arguments,
        {'mode': BookingMode.online, 'entryCheck': isA<Future<bool>>()});
  });

  testWidgets('ID-45: the need of the benefit goes along by name',
      (tester) async {
    isBookingV2Enabled = () => true;
    final route = await open(tester, Const.BENEFIT_BOOKING_AT_CLINIC,
        specialtyNames: const ['Cơ xương khớp']);
    expect((route?.arguments as Map)['specialtyNames'], ['Cơ xương khớp']);
  });

  group('flag on: the check runs behind the open flow', () {
    late Completer<ApiResult<BookingCheckResponse>> answer;
    late Future<bool> entryCheck;

    ApiResult<BookingCheckResponse> check(bool allowed) => ApiResult.success(
            data: BookingCheckResponse.fromJson(<String, dynamic>{
          'meta': {'success': true},
          'data': {'mode': 'online', 'allowed': allowed},
        }));

    /// Taps with the check held back: the flow is open already.
    Future<void> openHeld(WidgetTester tester) async {
      isBookingV2Enabled = () => true;
      answer = Completer();
      BenefitBookingQuotaGate.fetchCheck = (_) => answer.future;
      await pumpLocalized(
        tester,
        builder: BotToastInit(),
        onGenerateRoute: (settings) {
          entryCheck = (settings.arguments as Map)['entryCheck'];
          return MaterialPageRoute(builder: (_) => const Text('flow'));
        },
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openBenefitBooking(context,
                bookingType: Const.BENEFIT_BOOKING_TELEMEDICINE),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('flow'), findsOneWidget);
    }

    testWidgets('quota left: stays', (tester) async {
      await openHeld(tester);
      answer.complete(check(true));
      await tester.pumpAndSettle();
      expect(await entryCheck, isTrue);
      expect(find.text('flow'), findsOneWidget);
      expect(find.byType(BenefitQuotaDialog), findsNothing);
    });

    testWidgets('no quota: back where it was opened, and told why',
        (tester) async {
      await openHeld(tester);
      answer.complete(check(false));
      await tester.pumpAndSettle();
      expect(await entryCheck, isFalse);
      expect(find.text('flow'), findsNothing);
      expect(find.byType(BenefitQuotaDialog), findsOneWidget);
    });

    testWidgets('no quota after the user left: nothing', (tester) async {
      await openHeld(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      answer.complete(check(false));
      await tester.pumpAndSettle();
      expect(find.byType(BenefitQuotaDialog), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('no answer in 5 seconds, or an error: goes on',
        (tester) async {
      await openHeld(tester);
      await tester.pump(const Duration(seconds: 6));
      expect(await entryCheck, isTrue);
      // Too late: the user may be halfway through.
      answer.complete(check(false));
      await tester.pumpAndSettle();
      expect(find.text('flow'), findsOneWidget);
      expect(find.byType(BenefitQuotaDialog), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await openHeld(tester);
      answer.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(await entryCheck, isTrue);
      expect(find.text('flow'), findsOneWidget);
    });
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
