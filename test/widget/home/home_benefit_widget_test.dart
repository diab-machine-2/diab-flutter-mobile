import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';
import 'package:medical/src/widget/home/widget/home_benefit.dart';

import '../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  final flag = isBookingV2Enabled;
  tearDown(() => isBookingV2Enabled = flag);

  for (final (on, route) in const [
    (true, NavigatorName.booking_v2_appointments),
    (false, NavigatorName.benefit_appointment_history),
  ]) {
    testWidgets('BOOKING_V2_ENABLED $on: "Lịch hẹn" opens $route',
        (tester) async {
      isBookingV2Enabled = () => on;
      final pushed = <RouteSettings>[];
      await pumpLocalized(
        tester,
        onGenerateRoute: (settings) {
          pushed.add(settings);
          return MaterialPageRoute(builder: (_) => const SizedBox());
        },
        home: const Scaffold(
          body: SingleChildScrollView(
            child: HomeBenefitSection(hasRecord: true, shortcutsConfig: ''),
          ),
        ),
      );
      pushed.clear();
      await tester.tap(find.text('Lịch hẹn'));
      await tester.pumpAndSettle();
      expect(pushed.single.name, route);
      expect(pushed.single.arguments, on ? {'withOrders': true} : null);
    });
  }

  for (final locale in const [Locale('vi'), Locale('en')]) {
    for (final hasRecord in const [false, true]) {
      testWidgets(
          'benefit section fits 360dp at text scale 1.3 '
          '(${locale.languageCode}, hasRecord: $hasRecord)', (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLocalized(
          tester,
          locale: locale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: HomeBenefitSection(
                    hasRecord: hasRecord, shortcutsConfig: ''),
              ),
            ),
          ),
        );

        // RenderFlex overflow would surface here.
        expect(tester.takeException(), isNull);

        // QA: a one-line title must not sit lower than the two-line one
        // in the other card.
        final clinicTitle = hasRecord
            ? R.string.home_benefit_book_clinic.tr()
            : R.string.kham_tai_phong_kham.tr();
        expect(tester.getTopLeft(find.text(clinicTitle)).dy,
            tester.getTopLeft(find.text(R.string.kham_tu_xa.tr())).dy);
      });
    }
  }
}
