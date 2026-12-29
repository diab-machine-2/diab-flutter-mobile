import 'package:flutter/widgets.dart';
import 'package:medical/src/utils/navigator_name.dart';

/// Opens HF9 for [id] from outside the booking flow: a push, the
/// notification list or a link. When that appointment is already on screen
/// it is replaced by a fresh one, so back does not show it twice.
void openBookingAppointment(NavigatorState? navigator, String id) {
  if (navigator == null) return;
  const name = NavigatorName.booking_v2_appointment;
  Route<dynamic>? top;
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  final settings = top?.settings;
  final shown = settings?.arguments;
  final arguments = <String, dynamic>{'id': id};
  if (settings?.name == name && shown is Map && shown['id'] == id) {
    navigator.pushReplacementNamed(name, arguments: arguments);
  } else {
    navigator.pushNamed(name, arguments: arguments);
  }
}
