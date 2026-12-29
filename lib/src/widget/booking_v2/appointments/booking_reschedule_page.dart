import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../common/booking_button.dart';
import '../common/booking_date_format.dart';
import '../common/booking_dialog.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_state_views.dart';
import '../common/booking_support_sheet.dart';
import '../time/booking_slot_view.dart';
import '../time/booking_time_cubit.dart';
import '../time/booking_time_views.dart';
import 'booking_appointment_view.dart';

/// "Đổi lịch" (RS2 / 9c): HF3 for a booked appointment, same doctor and
/// clinic. Pops with the server's answer, or with nothing on back.
class BookingReschedulePage extends StatelessWidget {
  const BookingReschedulePage({
    super.key,
    required this.appointment,
    required this.repository,
  });

  final BookingAppointment appointment;
  final BookingRepository repository;

  @override
  Widget build(BuildContext context) {
    final clinic = appointment.clinic;
    final mode = appointment.mode;
    return BlocProvider(
      create: (_) => BookingTimeCubit(
        repository,
        clinic == null || mode == null
            ? null
            : BookingSlotQuery(
                clinicId: clinic.id,
                mode: mode,
                branchId: appointment.branch?.id,
                doctorId: appointment.doctor?.id,
                excludeAppointmentId: appointment.id,
              ),
        // Its own time is free again for the server, but not a change.
        hiddenStartAt: appointment.startAt,
      )..load(),
      child: _RescheduleView(appointment: appointment, repository: repository),
    );
  }
}

class _RescheduleView extends StatefulWidget {
  const _RescheduleView({required this.appointment, required this.repository});

  final BookingAppointment appointment;
  final BookingRepository repository;

  @override
  State<_RescheduleView> createState() => _RescheduleViewState();
}

class _RescheduleViewState extends State<_RescheduleView> {
  BookingSlot? _slot;
  bool _sending = false;
  BookingFailure? _failure;

  void _pick(BookingSlot? slot) {
    if (_sending || slot == null || !slot.isSelectable) return;
    setState(() => _slot = slot);
  }

  Future<void> _submit(BookingSlot slot) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _failure = null;
    });
    final result = await widget.repository.reschedule(
      widget.appointment.id,
      RescheduleBookingRequest(
          startAt: slot.startAt,
          branchId: slot.branchId ?? widget.appointment.branch?.id),
    );
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure == null ||
        failure.code == BookingFailure.actionLocked ||
        failure.code == BookingFailure.conflict ||
        failure.code == BookingFailure.notFound) {
      Navigator.of(context).pop(result);
      return;
    }
    if (failure.code == BookingFailure.slotTaken) {
      await _slotTaken(slot);
      return;
    }
    if (failure.code == BookingFailure.customerOverlap) {
      setState(() => _sending = false);
      await showBookingOverlapDialog(context, failure);
      return;
    }
    setState(() {
      _sending = false;
      _failure = failure;
    });
  }

  /// 5c, on this page: the times are asked for again.
  Future<void> _slotTaken(BookingSlot slot) async {
    final locale = context.locale.languageCode;
    final at = BookingTime.wall(slot.startAt);
    setState(() => _sending = false);
    await showBookingConfirmDialog(
      context,
      title: R.string.booking_slot_taken_title.tr(),
      message: at == null
          ? R.string.booking_err_slot_taken.tr()
          : R.string.booking_slot_taken_message.tr(args: [
              '${bookingHour(at)}, ${bookingWeekday(at, locale)} '
                  '${bookingDayMonth(at)}',
            ]),
      confirmLabel: R.string.booking_choose_other_time.tr(),
      barrierDismissible: false,
    );
    if (!mounted) return;
    setState(() => _slot = null);
    context.read<BookingTimeCubit>().retry();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.repository.cachedBootstrap?.config;
    final state = context.watch<BookingTimeCubit>().state;
    final locale = context.locale.languageCode;
    // Always a time selected, as on HF3; a refresh keeps the pick.
    final slot = state is BookingTimeLoaded
        ? bookingInitialSlot(state.result, current: _slot)
        : null;
    final at = BookingTime.wall(slot?.startAt);
    void support() => showBookingSupportSheet(
          context,
          config: config,
          message: widget.appointment.isOnline
              ? R.string.booking_support_message_online.tr()
              : null,
        );
    final header = _header();
    return PopScope<Object?>(
      canPop: !_sending,
      child: BookingScaffold(
        title: R.string.booking_time_title.tr(),
        onBack: () => Navigator.of(context).maybePop(),
        onSupport: _sending ? null : support,
        bottom: switch (state) {
          BookingTimeEmpty() =>
            BookingButton(label: R.string.contact.tr(), onPressed: support),
          BookingTimeLoading() || BookingTimeLoaded() => BookingButton(
              label: at == null
                  ? R.string.booking_time_choose.tr()
                  : R.string.booking_change_to.tr(args: [
                      bookingHour(at),
                      bookingShortDate(at, locale),
                    ]),
              loading: _sending,
              onPressed: slot == null ? null : () => _submit(slot),
            ),
          _ => null,
        },
        body: switch (state) {
          BookingTimeLoading() => BookingTimeSkeleton(header: header),
          BookingTimeError(:final failure) => BookingErrorView(
              failure: failure,
              onRetry: context.read<BookingTimeCubit>().retry,
            ),
          BookingTimeEmpty() => ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                ...header,
                BookingNoTimeCard(
                  title: R.string.booking_no_free_time.tr(),
                  hint: R.string.booking_change_empty_hint.tr(),
                ),
              ],
            ),
          BookingTimeLoaded() => ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                if (_failure != null) ...[
                  BookingErrorBanner(message: _failure!.displayMessage),
                  const SizedBox(height: 12),
                ],
                ...header,
                BookingTimeCard(
                  state: state,
                  selected: slot,
                  locale: locale,
                  onDay: (day) => _pick(day.earliestSelectable),
                  onSlot: _pick,
                ),
              ],
            ),
        },
      ),
    );
  }

  List<Widget> _header() {
    final a = widget.appointment;
    final doctor = a.cardDoctor;
    return [
      if (doctor != null) ...[
        BookingDoctorSummary(
            doctor: doctor, specialties: a.doctor?.specialtiesText ?? ''),
        const SizedBox(height: 12),
      ],
      _CurrentTime(startAt: a.startAt),
      const SizedBox(height: 12),
    ];
  }
}

/// "LỊCH HIỆN TẠI / 13:30 · Thứ Năm, 16/07/2026".
class _CurrentTime extends StatelessWidget {
  const _CurrentTime({required this.startAt});

  final String? startAt;

  @override
  Widget build(BuildContext context) {
    final at = BookingTime.wall(startAt);
    if (at == null) return const SizedBox.shrink();
    final style = R.style.boldNormalStyle
        .copyWith(color: R.color.bookingReasonCardText);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: R.color.bookingReasonCardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: R.color.bookingReasonCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            R.string.booking_change_current.tr().toUpperCase(),
            style: style.copyWith(fontSize: 11, letterSpacing: 0.6),
          ),
          const SizedBox(height: 4),
          Text(
            '${bookingHour(at)} · '
            '${bookingFullDate(at, context.locale.languageCode)}',
            style: R.style.boldNormalStyle.copyWith(fontSize: 15),
          ),
        ],
      ),
    );
  }
}
