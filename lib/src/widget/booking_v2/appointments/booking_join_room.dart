import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_time.dart';
import 'package:medical/src/service/zoom_service.dart';

import '../common/booking_button.dart';
import 'booking_appointment_view.dart';

/// Joins a room with the Zoom SDK, inside the app. Overridable in tests.
Future<void> Function(
  String meetingId,
  String password, {
  VoidCallback? onJoinFailed,
}) openBookingRoom = ZoomService().launchZoomMeeting;

/// HF9 online "Vào phòng khám": lights up when the server says the room can
/// be entered ([BookingVideo.isOpen]).
class BookingJoinRoom extends StatefulWidget {
  const BookingJoinRoom({
    super.key,
    required this.video,
    required this.onJoinFailed,
  });

  final BookingVideo? video;

  /// Zoom did not let the user in. May come once Zoom has already closed.
  final VoidCallback onJoinFailed;

  @override
  State<BookingJoinRoom> createState() => _BookingJoinRoomState();
}

class _BookingJoinRoomState extends State<BookingJoinRoom> {
  bool _joining = false;

  Future<void> _join(BookingVideo video) async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await openBookingRoom(
        video.meetingNumber!,
        video.passcode,
        onJoinFailed: widget.onJoinFailed,
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.video;
    final open = video != null && video.isOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookingButton(
          label: R.string.booking_join_room.tr(),
          loading: _joining,
          onPressed: open ? () => _join(video) : null,
        ),
        if (!open) ...[
          const SizedBox(height: 6),
          Text(
            R.string.booking_join_room_hint.tr(),
            style: R.style.smallTextStyle.neutral3,
          ),
        ],
      ],
    );
  }
}

/// How often HF9 asks whether the doctor opened the room.
const bookingRoomPollInterval = Duration(seconds: 15);

/// Whether [a]'s room may open any moment: from half an hour before the visit
/// to an hour after its end (a doctor running late), and not open yet.
bool isWaitingForBookingRoom(BookingAppointment a, BookingClock clock) {
  if (!a.isOnline ||
      !a.status.isUpcoming ||
      a.status == BookingAppointmentStatus.waitingPayment ||
      (a.video?.isOpen ?? false)) {
    return false;
  }
  final start = BookingTime.instant(a.startAt);
  if (start == null) return false;
  final end = BookingTime.instant(a.endAt) ?? start;
  final now = clock.now();
  return now.isAfter(start.subtract(const Duration(minutes: 30))) &&
      now.isBefore(end.add(const Duration(hours: 1)));
}
