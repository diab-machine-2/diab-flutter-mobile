import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_status_chip.dart';
import 'booking_appointment_view.dart';
import 'booking_hold_countdown.dart';

/// One appointment of DS1 / DS2.
class BookingAppointmentCard extends StatelessWidget {
  const BookingAppointmentCard({
    super.key,
    required this.appointment,
    required this.clock,
    required this.onTap,
    this.onHoldExpired,
  });

  final BookingAppointment appointment;
  final BookingClock clock;
  final VoidCallback onTap;
  final VoidCallback? onHoldExpired;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final at = BookingTime.wall(a.startAt);
    final hold = a.status == BookingAppointmentStatus.waitingPayment
        ? a.holdExpiresAt
        : null;
    final place =
        a.isOnline ? R.string.booking_online_zoom.tr() : a.placeName;
    return BookingCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  bookingTimeRange(a.startAt, a.endAt),
                  style: R.style.boldXLargeStyle
                      .copyWith(color: R.color.accentColor),
                ),
              ),
              const SizedBox(width: 8),
              // Up to half the width: a long label wraps.
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.45),
                child: BookingStatusChip(
                    status: a.status, serverLabel: a.statusLabel),
              ),
            ],
          ),
          if (at != null) ...[
            const SizedBox(height: 2),
            Text(
              bookingFullDate(at, context.locale.languageCode),
              style: R.style.normalTextStyle.neutral3,
            ),
          ],
          const SizedBox(height: 8),
          Text(a.doctorLine, style: R.style.boldNormalStyle),
          if (place.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(place, style: R.style.normalTextStyle.neutral3),
          ],
          if (hold != null) ...[
            const SizedBox(height: 12),
            BookingHoldCountdown(
                clock: clock, deadline: hold, onExpired: onHoldExpired),
          ],
        ],
      ),
    );
  }
}
