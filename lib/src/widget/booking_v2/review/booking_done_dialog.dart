import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../common/booking_button.dart';
import '../common/booking_date_format.dart';

enum BookingDoneAction { close, home, viewAppointment }

/// HF6 "Đặt lịch thành công", once the server confirmed the booking
/// (offline: right after it; online: after the payment). Closed only by its
/// buttons. [canView] adds "Xem lịch hẹn".
Future<BookingDoneAction> showBookingDoneDialog(
  BuildContext context,
  BookingAppointment appointment, {
  required bool canView,
}) async {
  final action = await showDialog<BookingDoneAction>(
    context: context,
    // The flow runs in a nested Navigator: cover its header too.
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (_) =>
        _BookingDoneDialog(appointment: appointment, canView: canView),
  );
  // System back.
  return action ?? BookingDoneAction.close;
}

class _BookingDoneDialog extends StatelessWidget {
  const _BookingDoneDialog({required this.appointment, required this.canView});

  final BookingAppointment appointment;
  final bool canView;

  @override
  Widget build(BuildContext context) {
    void close(BookingDoneAction action) => Navigator.of(context).pop(action);
    final at = BookingTime.wall(appointment.createdAt);
    final waitingDoctor =
        appointment.status == BookingAppointmentStatus.waitingDoctor;
    final title = R.string.booking_success_dialog_title
        .tr()
        .split('\n')
        .map((line) => line.trim())
        .join('\n');
    return Dialog(
      backgroundColor: R.color.white,
      surfaceTintColor: R.color.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: R.string.close.tr(),
                icon: Icon(Icons.close, color: R.color.color0xff5E6566),
                onPressed: () => close(BookingDoneAction.close),
              ),
            ),
            Icon(Icons.check_circle,
                size: 52, color: R.color.bookingStatusSuccessText),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: R.style.boldXXLargeStyle.copyWith(
                  color: R.color.mainColor, fontSize: 32, height: 1.2),
            ),
            if (at != null) ...[
              const SizedBox(height: 12),
              Text(
                R.string.booking_done_at.tr(args: [
                  bookingHour(at),
                  '${bookingDayMonth(at)}/${at.year}',
                ]),
                textAlign: TextAlign.center,
                style: R.style.normalTextStyle,
              ),
            ],
            if (waitingDoctor) ...[
              const SizedBox(height: 4),
              Text(
                R.string.booking_done_waiting_doctor.tr(),
                textAlign: TextAlign.center,
                style: R.style.normalTextStyle.neutral3,
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: BookingButton(
                    label: R.string.back_home_page.tr(),
                    variant: canView
                        ? BookingButtonVariant.outline
                        : BookingButtonVariant.primary,
                    onPressed: () => close(BookingDoneAction.home),
                  ),
                ),
                if (canView) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: BookingButton(
                      label: R.string.booking_view_appointment.tr(),
                      onPressed: () => close(BookingDoneAction.viewAppointment),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
