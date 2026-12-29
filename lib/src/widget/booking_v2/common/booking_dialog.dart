import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_button.dart';

/// `booking_customer_overlap`: the user already has an appointment then.
Future<void> showBookingOverlapDialog(
        BuildContext context, BookingFailure failure) =>
    showBookingConfirmDialog(
      context,
      title: R.string.booking_overlap_title.tr(),
      message: failure.displayMessage,
      confirmLabel: R.string.booking_choose_other_time.tr(),
      barrierDismissible: false,
    );

/// The flow's warning dialog, with a cancel/confirm pair (screens 10, 9b) or,
/// without [cancelLabel], a single button (5c).
///
/// True only when confirmed: cancel, back and a tap outside are all false.
Future<bool> showBookingConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
  bool barrierDismissible = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    // The flow runs in a nested Navigator: cover its header too.
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    builder: (_) => _BookingConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return confirmed ?? false;
}

class _BookingConfirmDialog extends StatelessWidget {
  const _BookingConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String? cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    final cancelLabel = this.cancelLabel;
    final confirm = BookingButton(
      label: confirmLabel,
      variant: destructive
          ? BookingButtonVariant.danger
          : BookingButtonVariant.primary,
      onPressed: () => Navigator.of(context).pop(true),
    );

    return Dialog(
      backgroundColor: R.color.white,
      surfaceTintColor: R.color.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Only the text scrolls, so the actions never leave the screen.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: R.color.bookingWarningIconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.warning_rounded,
                        size: 30,
                        color: R.color.color0xffE5B440,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: R.style.boldXLargeStyle
                          .copyWith(color: R.color.accentColor),
                    ),
                    if (message != null && message.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: R.style.normalTextStyle.neutral3,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (cancelLabel == null)
              confirm
            else
              Row(
                children: [
                  Expanded(
                    child: BookingButton(
                      label: cancelLabel,
                      variant: BookingButtonVariant.outline,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: confirm),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
