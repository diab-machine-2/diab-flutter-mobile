import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';

/// Label and colours of a status, shared by the list and the detail screens.
extension BookingAppointmentStatusStyle on BookingAppointmentStatus {
  /// In Vietnamese, the server's own `statusLabel` ([serverLabel]), as the BE
  /// doc asks. It has no English yet, so other languages (and a missing
  /// label) use the app's strings. Empty for an unknown status without one.
  ///
  /// [BookingAppointmentStatus.waitingDoctor] is a confirmed visit whose doctor
  /// DiaB still picks: "Đã xác nhận" as on the portal (ID-61), whatever the
  /// server's label says.
  String label({String? serverLabel, required String languageCode}) {
    final fromServer = serverLabel?.trim() ?? '';
    if (languageCode == 'vi' &&
        fromServer.isNotEmpty &&
        this != BookingAppointmentStatus.waitingDoctor) {
      return fromServer;
    }
    return _localLabel ?? fromServer;
  }

  String? get _localLabel => switch (this) {
        BookingAppointmentStatus.waitingPayment =>
          R.string.booking_status_waiting_payment.tr(),
        BookingAppointmentStatus.waitingConfirm =>
          R.string.booking_status_waiting_confirm.tr(),
        BookingAppointmentStatus.waitingDoctor ||
        BookingAppointmentStatus.confirmed =>
          R.string.confirmed.tr(),
        BookingAppointmentStatus.inProgress =>
          R.string.booking_status_in_progress.tr(),
        BookingAppointmentStatus.completed =>
          R.string.booking_status_completed.tr(),
        BookingAppointmentStatus.noShow => R.string.booking_status_no_show.tr(),
        // PO: one label, whatever happens to the money.
        BookingAppointmentStatus.cancelled ||
        BookingAppointmentStatus.refundPending ||
        BookingAppointmentStatus.refunded =>
          R.string.booking_status_cancelled.tr(),
        BookingAppointmentStatus.unknown => null,
      };

  Color get textColor => switch (this) {
        BookingAppointmentStatus.inProgress => R.color.color0xff004ED5,
        BookingAppointmentStatus.waitingDoctor ||
        BookingAppointmentStatus.confirmed =>
          R.color.bookingStatusSuccessText,
        BookingAppointmentStatus.waitingPayment ||
        BookingAppointmentStatus.waitingConfirm =>
          R.color.color0xff95682E,
        BookingAppointmentStatus.noShow => R.color.attentionText,
        BookingAppointmentStatus.completed ||
        BookingAppointmentStatus.cancelled ||
        BookingAppointmentStatus.refundPending ||
        BookingAppointmentStatus.refunded ||
        BookingAppointmentStatus.unknown =>
          R.color.color0xff5E6566,
      };

  Color get backgroundColor => switch (this) {
        BookingAppointmentStatus.inProgress => R.color.bookingStatusInfoBg,
        BookingAppointmentStatus.waitingDoctor ||
        BookingAppointmentStatus.confirmed =>
          R.color.bookingStatusSuccessBg,
        BookingAppointmentStatus.waitingPayment ||
        BookingAppointmentStatus.waitingConfirm =>
          R.color.bookingStatusWarningBg,
        BookingAppointmentStatus.noShow => R.color.color0xffFDE9E9,
        BookingAppointmentStatus.completed ||
        BookingAppointmentStatus.cancelled ||
        BookingAppointmentStatus.refundPending ||
        BookingAppointmentStatus.refunded ||
        BookingAppointmentStatus.unknown =>
          R.color.bookingStatusNeutralBg,
      };
}

class BookingStatusChip extends StatelessWidget {
  const BookingStatusChip({
    super.key,
    required this.status,
    this.serverLabel,
  });

  final BookingAppointmentStatus status;

  /// The appointment's `statusLabel`.
  final String? serverLabel;

  @override
  Widget build(BuildContext context) {
    final label = status.label(
      serverLabel: serverLabel,
      languageCode: Localizations.localeOf(context).languageCode,
    );
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.backgroundColor,
        borderRadius: BorderRadius.circular(12.5),
      ),
      // Wraps when squeezed: "Chờ hoàn tiền" must not be cut off.
      child: Text(
        label,
        style: R.style.boldSmallStyle.copyWith(color: status.textColor),
      ),
    );
  }
}
