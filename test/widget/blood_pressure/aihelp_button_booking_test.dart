import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/BloodPressure/bloodpressure_result.dto.dart';
import 'package:medical/src/widget/BloodPressure/widget/aihelp_button.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flag.dart';

import '../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  final flag = isBookingV2Enabled;
  tearDown(() => isBookingV2Enabled = flag);

  testWidgets('new flow on: high blood pressure opens the online flow',
      (tester) async {
    isBookingV2Enabled = () => true;
    final pushed = <RouteSettings>[];
    await pumpLocalized(
      tester,
      home: const Scaffold(
        body: AIHelpButton(rangeType: BloodPressureRangeType.very_high),
      ),
      onGenerateRoute: (settings) {
        pushed.add(settings);
        return MaterialPageRoute(builder: (_) => const SizedBox());
      },
    );
    pushed.clear();
    await tester.tap(find.byType(AIHelpButton));
    await tester.pumpAndSettle();
    expect(pushed.single.name, NavigatorName.booking_v2);
    expect(pushed.single.arguments, {'mode': BookingMode.online});
  });
}
