import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../common/booking_button.dart';
import '../common/booking_date_format.dart';
import '../common/booking_state_views.dart';

/// Longest `reason` the server takes.
const _maxReason = 250;

/// "Huỷ lịch hẹn?" (RS5): the server's reasons, a note, and the request
/// itself, so a failure can be tried again without picking the reason twice.
///
/// Null when kept. A failure that another try can't fix (too late, changed
/// meanwhile) also closes the sheet, for the page to tell and reload.
Future<BookingResult<BookingAppointment>?> showBookingCancelSheet(
  BuildContext context, {
  required BookingAppointment appointment,
  required BookingRepository repository,
}) =>
    showModalBottomSheet<BookingResult<BookingAppointment>>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: R.color.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _CancelSheet(appointment: appointment, repository: repository),
    );

class _CancelSheet extends StatefulWidget {
  const _CancelSheet({required this.appointment, required this.repository});

  final BookingAppointment appointment;
  final BookingRepository repository;

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  final _note = TextEditingController();
  String? _code;
  bool _sending = false;
  BookingFailure? _failure;

  @override
  void initState() {
    super.initState();
    _note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// PO: a reason is needed, picked or typed.
  bool get _hasReason => _code != null || _note.text.trim().isNotEmpty;

  Future<void> _cancel() async {
    if (_sending || !_hasReason) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _failure = null;
    });
    final note = _note.text.trim();
    final result = await widget.repository.cancel(
      widget.appointment.id,
      CancelBookingRequest(
          reasonCode: _code, reason: note.isEmpty ? null : note),
    );
    if (!mounted) return;
    final failure = result.failureOrNull;
    final settled = failure == null ||
        failure.code == BookingFailure.actionLocked ||
        failure.code == BookingFailure.conflict ||
        failure.code == BookingFailure.notFound;
    if (settled) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      _sending = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final at = BookingTime.wall(widget.appointment.startAt);
    final locale = context.locale.languageCode;
    final reasons = widget.repository.cachedBootstrap?.config.cancelReasons ??
        const <BookingCancelReason>[];
    return PopScope<Object?>(
      canPop: !_sending,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Only this part scrolls: the buttons stay above the keyboard.
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        R.string.booking_cancel_title.tr(),
                        style: R.style.boldXLargeStyle
                            .copyWith(color: R.color.accentColor),
                      ),
                      if (at != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          R.string.booking_cancel_message.tr(args: [
                            bookingHour(at),
                            '${bookingWeekday(at, locale)} '
                                '${bookingDayMonth(at)}',
                          ]),
                          style: R.style.normalTextStyle.neutral3,
                        ),
                      ],
                      const SizedBox(height: 8),
                      for (final reason in reasons)
                        if ((reason.label ?? '').isNotEmpty)
                          _ReasonLine(
                            label: reason.label!,
                            selected: reason.code == _code,
                            // A second tap takes it back.
                            onTap: _sending
                                ? null
                                : () => setState(() => _code =
                                    reason.code == _code ? null : reason.code),
                          ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _note,
                        enabled: !_sending,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: _maxReason,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        textCapitalization: TextCapitalization.sentences,
                        style: R.style.normalTextStyle,
                        decoration: InputDecoration(
                          hintText: R.string.booking_cancel_note_hint.tr(),
                          hintStyle: R.style.normalTextStyle.neutral3,
                          contentPadding: const EdgeInsets.all(12),
                          enabledBorder: _border(R.color.color0xffDADEDF),
                          disabledBorder: _border(R.color.color0xffDADEDF),
                          focusedBorder: _border(R.color.main_1),
                        ),
                      ),
                      if (_failure != null) ...[
                        const SizedBox(height: 8),
                        BookingErrorBanner(message: _failure!.displayMessage),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: BookingButton(
                        label: R.string.booking_cancel_keep.tr(),
                        variant: BookingButtonVariant.outline,
                        onPressed: _sending
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BookingButton(
                        label: R.string.booking_cancel_action.tr(),
                        variant: BookingButtonVariant.danger,
                        loading: _sending,
                        onPressed: _hasReason ? _cancel : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color),
      );
}

class _ReasonLine extends StatelessWidget {
  const _ReasonLine({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: selected ? R.color.main_1 : R.color.color0xff5E6566,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: R.style.normalTextStyle)),
              ],
            ),
          ),
        ),
      );
}
