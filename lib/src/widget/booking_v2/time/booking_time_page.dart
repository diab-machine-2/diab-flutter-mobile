import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../booking_v2_flow_page.dart';
import '../common/booking_button.dart';
import '../common/booking_date_format.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_state_views.dart';
import '../common/booking_support_sheet.dart';
import '../flow/booking_flow_cubit.dart';
import 'booking_slot_view.dart';
import 'booking_time_cubit.dart';
import 'booking_time_views.dart';

/// HF3 "Thời gian khám" (3b, 3c, 3d, 3f).
///
/// The date strip lists only days with a free time; each day shows its
/// half-day groups (Sáng / Chiều / Tối) that have one. A time is always
/// selected (PO, 2026-12-21): the one [hint] points to (a session picked on
/// HF2c), else the earliest; tapping a day selects its earliest time.
class BookingTimePage extends StatelessWidget {
  const BookingTimePage({super.key, this.hint});

  final BookingSlotHint? hint;

  @override
  Widget build(BuildContext context) {
    final flow = context.read<BookingFlowCubit>();
    return BlocProvider(
      create: (_) =>
          BookingTimeCubit(flow.repository, flow.state.slotQuery)..load(),
      child: _BookingTimeView(hint: hint),
    );
  }
}

class _BookingTimeView extends StatefulWidget {
  const _BookingTimeView({this.hint});

  final BookingSlotHint? hint;

  @override
  State<_BookingTimeView> createState() => _BookingTimeViewState();
}

class _BookingTimeViewState extends State<_BookingTimeView> {
  /// Used for the first answer only; refreshes keep the user's pick.
  late BookingSlotHint? _hint = widget.hint;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // A cached answer is already there (no listener call for it). Not
    // during build: selecting rebuilds the flow's listeners.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.read<BookingTimeCubit>().state;
      if (state is BookingTimeLoaded) _autoSelect(state);
    });
  }

  /// Keeps a selectable time selected (see [bookingInitialSlot]).
  void _autoSelect(BookingTimeLoaded state) {
    final cubit = context.read<BookingFlowCubit>();
    final current = cubit.state.slot;
    final pick = bookingInitialSlot(state.result,
        current: current, hint: current == null ? _hint : null);
    _hint = null;
    if (pick == null) return;
    if (pick.startAt == current?.startAt &&
        cubit.state.slotPrice == state.result.price) {
      return;
    }
    cubit.selectSlot(pick, price: state.result.price);
  }

  void _tapDay(BookingTimeLoaded state, BookingSlotDay day) {
    final slot = day.earliestSelectable;
    if (slot == null) return;
    context.read<BookingFlowCubit>().selectSlot(slot, price: state.result.price);
  }

  void _tapSlot(BookingTimeLoaded state, BookingSlot slot) {
    if (!slot.isSelectable) return;
    context.read<BookingFlowCubit>().selectSlot(slot, price: state.result.price);
  }

  Future<void> _next(BookingFlowState flow) async {
    final next = flow.stepAfter(BookingStep.time);
    if (next == null || _leaving) return;
    _leaving = true;
    pushBookingStep(context, next);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _leaving = false;
  }

  @override
  Widget build(BuildContext context) {
    final flow = context.watch<BookingFlowCubit>().state;
    final config =
        context.read<BookingFlowCubit>().repository.cachedBootstrap?.config;
    final state = context.watch<BookingTimeCubit>().state;
    final locale = context.locale.languageCode;
    final slot = flow.slot;
    final slotAt = BookingTime.wall(slot?.startAt);
    final ready = state is BookingTimeLoaded && slot != null && slotAt != null;
    final header = [
      if (flow.doctor != null) ...[
        BookingDoctorSummary(doctor: flow.doctor!),
        const SizedBox(height: 12),
      ],
    ];

    return BlocListener<BookingTimeCubit, BookingTimeState>(
      listener: (context, state) {
        if (state is BookingTimeLoaded) _autoSelect(state);
      },
      child: BookingScaffold(
        title: R.string.booking_time_title.tr(),
        onBack: () => popBookingStep(context),
        onSupport: bookingHasSupport(config)
            ? () => showBookingSupportSheet(context, config: config)
            : null,
        bottom: switch (state) {
          BookingTimeEmpty() => BookingButton(
              label: _NoTime.of(flow).action,
              onPressed: () => _NoTime.of(flow).go(context),
            ),
          BookingTimeLoading() || BookingTimeLoaded() => BookingButton(
              label: ready
                  ? R.string.booking_time_choose_at.tr(args: [
                      '${bookingHour(slotAt)}, ${bookingShortDate(slotAt, locale)}'
                    ])
                  : R.string.booking_time_choose.tr(),
              onPressed: ready ? () => _next(flow) : null,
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
                  title: _NoTime.of(flow).title,
                  hint: _NoTime.of(flow).hint,
                ),
              ],
            ),
          BookingTimeLoaded() => ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                ...header,
                BookingTimeCard(
                  state: state,
                  selected: slot,
                  locale: locale,
                  onDay: (d) => _tapDay(state, d),
                  onSlot: (s) => _tapSlot(state, s),
                ),
              ],
            ),
        },
      ),
    );
  }
}

/// What 3c / 3d says and offers when nothing is free in 30 days:
/// - a doctor picked online (3c): pick another doctor;
/// - online without a doctor (3d): the same need at the clinic;
/// - offline: another branch, or another clinic when it has no branch pick.
class _NoTime {
  const _NoTime({
    required this.title,
    required this.hint,
    required this.action,
    required this.go,
  });

  factory _NoTime.of(BookingFlowState flow) {
    if (flow.mode == BookingMode.online) {
      if (flow.doctor != null) {
        return _NoTime(
          title: R.string.booking_time_doctor_empty.tr(),
          hint: R.string.booking_time_doctor_empty_hint.tr(),
          action: R.string.booking_time_other_doctor.tr(),
          go: (c) => popToBookingStep(c, BookingStep.doctor),
        );
      }
      return _NoTime(
        title: R.string.booking_no_free_time.tr(),
        hint: R.string.booking_time_online_empty_hint.tr(),
        action: R.string.booking_time_go_offline.tr(),
        go: switchBookingToOffline,
      );
    }
    final branch = flow.needsBranch;
    return _NoTime(
      title: R.string.booking_no_free_time.tr(),
      hint: branch
          ? R.string.booking_time_offline_empty_hint.tr()
          : R.string.booking_time_clinic_empty_hint.tr(),
      action: branch
          ? R.string.booking_time_other_branch.tr()
          : R.string.booking_time_other_clinic.tr(),
      go: (c) => popToBookingStep(c, BookingStep.clinic),
    );
  }

  final String title;
  final String hint;
  final String action;
  final void Function(BuildContext context) go;
}
