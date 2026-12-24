import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';
import 'package:medical/src/widget/home/home_daily_care.dart';
import 'package:medical/src/widget/home/home_remote_config.dart';
import 'package:medical/src/widget/home/home_view_flags.dart';

import '../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  final original = isBookingV2Enabled;
  tearDown(() => isBookingV2Enabled = original);

  /// Taps the tile of [slug] and returns the route it opened.
  Future<RouteSettings> open(WidgetTester tester, String slug) async {
    RouteSettings? opened;
    await pumpLocalized(
      tester,
      onGenerateRoute: (settings) {
        opened = settings;
        return MaterialPageRoute(builder: (_) => const SizedBox());
      },
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => HomeDailyCareNavigator.open(
              context, HomeDailyCareCatalog.item(slug)!),
          child: const Text('open'),
        ),
      ),
    );
    opened = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return opened!;
  }

  group('BOOKING_V2_ENABLED on', () {
    setUp(() => isBookingV2Enabled = () => true);

    testWidgets('"Khám tại phòng khám" opens the clinic flow', (tester) async {
      final route = await open(tester, HomeDailyCareSlug.atClinic);
      expect(route.name, NavigatorName.booking_v2);
      expect(route.arguments, {'mode': BookingMode.offline});
    });

    testWidgets('"Khám từ xa" opens the online flow', (tester) async {
      final route = await open(tester, HomeDailyCareSlug.telemedicine);
      expect(route.name, NavigatorName.booking_v2);
      expect(route.arguments, {'mode': BookingMode.online});
    });

    testWidgets('"Lịch hẹn" opens the appointment list', (tester) async {
      final route = await open(tester, HomeDailyCareSlug.appointments);
      expect(route.name, NavigatorName.booking_v2_appointments);
      expect(find.text(R.string.benefit_calendar.tr()), findsNothing);
    });
  });

  group('BOOKING_V2_ENABLED off', () {
    setUp(() => isBookingV2Enabled = () => false);

    testWidgets('both booking tiles keep the old screens', (tester) async {
      final clinic = await open(tester, HomeDailyCareSlug.atClinic);
      expect(clinic.name, NavigatorName.booking_clinic);
      expect(clinic.arguments, isNull);
      Navigator.of(tester.element(find.byType(SizedBox).last)).pop();
      await tester.pumpAndSettle();
      final online = await open(tester, HomeDailyCareSlug.telemedicine);
      expect(online.name, NavigatorName.booking_doctor);
      expect(online.arguments, isNull);
    });

    test('there is no "Lịch hẹn" tile', () {
      expect(HomeDailyCareCatalog.item(HomeDailyCareSlug.appointments), isNull);
    });
  });

  test('"Xem tất cả" lists "Lịch hẹn" by default', () {
    expect(const HomeDailyCareConfig().allFor(const HomeViewFlags()),
        contains(HomeDailyCareSlug.appointments));
  });
}
