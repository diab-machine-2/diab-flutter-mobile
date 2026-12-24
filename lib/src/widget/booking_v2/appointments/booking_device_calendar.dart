import 'package:add_2_calendar_new/add_2_calendar_new.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import 'booking_appointment_view.dart';

/// Opens the phone's calendar with the event filled in. Tests swap it.
@visibleForTesting
Future<bool> Function(Event event) bookingCalendarOpener =
    Add2Calendar.addEvent2Cal;

/// "Thêm vào lịch" (RS1), same package as the webinar. False when no
/// calendar app opened.
Future<bool> addBookingToCalendar(BookingAppointment a) async {
  final event = bookingCalendarEvent(a);
  if (event == null) return false;
  try {
    return await bookingCalendarOpener(event);
  } catch (_) {
    return false;
  }
}

/// Null without a start time. The reason for the visit stays out: the
/// calendar may be shared.
@visibleForTesting
Event? bookingCalendarEvent(BookingAppointment a) {
  // The absolute moment: right on a phone set to another time zone too.
  final start = BookingTime.instant(a.startAt)?.toLocal();
  if (start == null) return null;
  final end = BookingTime.instant(a.endAt)?.toLocal() ??
      start.add(const Duration(minutes: 30));
  final address = [a.placeName, a.branch?.address]
      .where((s) => s != null && s.isNotEmpty)
      .join(', ');
  return Event(
    title: R.string.booking_calendar_event_title
        .tr(args: [a.clinic?.name ?? a.placeName]),
    description: [
      if (a.code != null) R.string.booking_code.tr(args: [a.code!]),
      if (a.doctor?.displayName != null) a.doctor!.displayName!,
    ].join('\n'),
    location: a.isOnline
        ? R.string.booking_online_zoom.tr()
        : address.isEmpty
            ? null
            : address,
    startDate: start,
    endDate: end,
  );
}
