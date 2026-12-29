import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_detail_page.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_open_appointment.dart';

void main() {
  late GlobalKey<NavigatorState> key;

  Future<void> pumpApp(WidgetTester tester) {
    key = GlobalKey();
    return tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: const Text('home'),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Text('${settings.name} ${settings.arguments}'),
      ),
    ));
  }

  Finder page(String id) =>
      find.text('${NavigatorName.booking_v2_appointment} {id: $id}');

  testWidgets('opens the appointment; back returns to where the user was',
      (tester) async {
    await pumpApp(tester);
    openBookingAppointment(key.currentState, 'a');
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('already on screen: refreshed, not stacked twice',
      (tester) async {
    await pumpApp(tester);
    openBookingAppointment(key.currentState, 'a');
    await tester.pumpAndSettle();
    openBookingAppointment(key.currentState, 'a');
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('another appointment goes on top', (tester) async {
    await pumpApp(tester);
    openBookingAppointment(key.currentState, 'a');
    await tester.pumpAndSettle();
    openBookingAppointment(key.currentState, 'b');
    await tester.pumpAndSettle();
    expect(page('b'), findsOneWidget);
    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
  });

  test('opened from the list, the page is recognised as well', () {
    final settings = bookingAppointmentRoute('a').settings;
    expect(settings.name, NavigatorName.booking_v2_appointment);
    expect(settings.arguments, {'id': 'a'});
  });

  test('no navigator yet: nothing happens', () {
    openBookingAppointment(null, 'a');
  });
}
