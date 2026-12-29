import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../booking_v2_flow_page.dart';
import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_state_views.dart';
import '../flow/booking_flow_cubit.dart';
import '../time/booking_slot_view.dart';
import 'booking_doctor_avatar.dart';
import 'booking_doctor_cubit.dart';
import 'booking_doctor_profile_page.dart';

/// HF2c "Chọn bác sĩ".
///
/// No "Tiếp tục" button (PO, 2026-12-21): tapping a doctor opens up to
/// three free sessions (`nextSessions`); "Chọn" on one opens HF3 on the
/// earliest time of that session, "Xem ngày khác" opens HF3 on the earliest
/// time overall. "Để DiaB chọn" shows only when the flow lets the customer
/// choose (`doctorChoice: customer`) and goes straight to HF3.
class BookingDoctorPage extends StatelessWidget {
  const BookingDoctorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final flow = context.read<BookingFlowCubit>();
    final s = flow.state;
    return BlocProvider(
      create: (_) => BookingDoctorCubit(
        flow.repository,
        clinicId: s.clinic?.id,
        mode: s.mode,
        branchId: s.mode == BookingMode.offline ? s.branch?.id : null,
        specialtyId: s.specialty?.id,
      )..load(),
      child: const _BookingDoctorView(),
    );
  }
}

class _BookingDoctorView extends StatefulWidget {
  const _BookingDoctorView();

  @override
  State<_BookingDoctorView> createState() => _BookingDoctorViewState();
}

class _BookingDoctorViewState extends State<_BookingDoctorView> {
  /// The doctor whose sessions are open; one at a time.
  String? _expandedId;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Back from HF3: the doctor picked before is open again.
    _expandedId = context.read<BookingFlowCubit>().state.doctor?.id;
  }

  void _toggle(BookingDoctor doctor) => setState(
      () => _expandedId = _expandedId == doctor.id ? null : doctor.id);

  Future<void> _go(void Function(BookingFlowCubit) pick,
      {BookingSlotHint? hint}) async {
    if (_leaving) return;
    final cubit = context.read<BookingFlowCubit>();
    pick(cubit);
    final next = cubit.state.stepAfter(BookingStep.doctor);
    if (next == null) return;
    _leaving = true;
    pushBookingStep(context, next, arguments: hint);
    // Re-armed once the push has started, so a double tap can't push twice.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _leaving = false;
  }

  /// BS2b; "Chọn bác sĩ này" there does the same as "Xem ngày khác" here.
  Future<void> _openProfile(BookingDoctor doctor, BookingMode mode) async {
    final flow = context.read<BookingFlowCubit>();
    final chosen = await openBookingDoctorProfile(
      context,
      repository: flow.repository,
      doctor: doctor,
      mode: mode,
    );
    if (chosen && mounted) await _go((c) => c.selectDoctor(doctor));
  }

  @override
  Widget build(BuildContext context) {
    final flow = context.watch<BookingFlowCubit>().state;
    final state = context.watch<BookingDoctorCubit>().state;
    final mode = flow.mode ?? BookingMode.offline;
    final diab = flow.flow?.canLetDiabChoose ?? false;

    final diabCard = diab
        ? _LetDiabChooseCard(
            selected: flow.letDiabChoose,
            onTap: () => _go((c) => c.letDiabChoose()),
          )
        : null;

    Widget withDiab(Widget body) => diabCard == null
        ? body
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: diabCard,
              ),
              Expanded(child: body),
            ],
          );

    return BookingScaffold(
      title: R.string.chon_bac_si.tr(),
      onBack: () => popBookingStep(context),
      body: switch (state) {
        BookingDoctorLoading() => const _DoctorListSkeleton(),
        BookingDoctorError(:final failure) => withDiab(BookingErrorView(
            failure: failure,
            onRetry: context.read<BookingDoctorCubit>().retry,
          )),
        BookingDoctorEmpty() => withDiab(BookingEmptyView(
            icon: Icons.person_search_outlined,
            title: R.string.booking_doctor_empty.tr(),
            message: diab
                ? R.string.booking_doctor_empty_let_diab.tr()
                : R.string.booking_try_later.tr(),
          )),
        BookingDoctorLoaded(:final doctors) => ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              if (diabCard != null) ...[diabCard, const SizedBox(height: 12)],
              for (final doctor in doctors) ...[
                _DoctorCard(
                  doctor: doctor,
                  mode: mode,
                  expanded: _expandedId == doctor.id,
                  selected: flow.doctor?.id == doctor.id,
                  onToggle: () => _toggle(doctor),
                  onSession: (session) => _go(
                    (c) => c.selectDoctor(doctor),
                    hint: BookingSlotHint.fromSession(session),
                  ),
                  onOtherDays: () => _go((c) => c.selectDoctor(doctor)),
                  onProfile: () => _openProfile(doctor, mode),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
      },
    );
  }
}

class _LetDiabChooseCard extends StatelessWidget {
  const _LetDiabChooseCard({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BookingCard(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: R.color.color0xffECFFFD,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.person_add_alt_1, color: R.color.main_1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(R.string.booking_doctor_let_diab.tr(),
                    style: R.style.boldNormalStyle),
                const SizedBox(height: 2),
                Text(
                  R.string.booking_doctor_let_diab_desc.tr(),
                  style: R.style.smallTextStyle
                      .copyWith(color: R.color.color0xff5E6566),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, color: R.color.textDark),
        ],
      ),
    );
  }
}

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({
    required this.doctor,
    required this.mode,
    required this.expanded,
    required this.selected,
    required this.onToggle,
    required this.onSession,
    required this.onOtherDays,
    required this.onProfile,
  });

  final BookingDoctor doctor;
  final BookingMode mode;
  final bool expanded;
  final bool selected;
  final VoidCallback onToggle;
  final ValueChanged<BookingDoctorSession> onSession;
  final VoidCallback onOtherDays;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.languageCode;
    final specialties = bookingDoctorSpecialtyLine(doctor);
    final years = doctor.yearsExperience;
    final price = doctor.priceFor(mode);
    final minutes = doctor.durationMinutes;
    final earliest = bookingHourAndDate(doctor.nextAvailableAt, locale);
    final sessions = doctor.nextSessions
        .where((s) => s.date != null)
        .take(3)
        .toList(growable: false);
    final hasTime = earliest.isNotEmpty || sessions.isNotEmpty;
    final grey =
        R.style.smallTextStyle.copyWith(color: R.color.color0xff5E6566);

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookingDoctorAvatar(doctor: doctor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (doctor.visitedBefore) ...[
                _VisitedBadge(),
                const SizedBox(height: 4),
              ],
              Text(
                doctor.nameForDisplay,
                style: R.style.boldLargeStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (specialties.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  specialties,
                  style: R.style.smallTextStyle.copyWith(color: R.color.main_1),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (years != null && years > 0) ...[
                const SizedBox(height: 2),
                Text(
                  R.string.booking_doctor_experience.tr(args: ['$years']),
                  style: grey,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          color: R.color.textDark,
        ),
      ],
    );

    final priceLine = Text.rich(
      TextSpan(children: [
        if (price != null)
          TextSpan(
              text: bookingPrice(price), style: R.style.boldNormalStyle),
        if (price != null && minutes != null) TextSpan(text: ' · ', style: grey),
        if (minutes != null)
          TextSpan(
            text: R.string.booking_doctor_minutes.tr(args: ['$minutes']),
            style: grey,
          ),
      ]),
    );

    return BookingCard(
      selected: selected || expanded,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 12),
                    Divider(height: 1, color: R.color.color0xffDADEDF),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (price != null || minutes != null) priceLine,
                              if (!expanded) ...[
                                const SizedBox(height: 2),
                                Text(
                                  earliest.isNotEmpty
                                      ? R.string.booking_doctor_earliest
                                          .tr(args: [earliest])
                                      : R.string.booking_no_free_time.tr(),
                                  style: R.style.boldSmallStyle.copyWith(
                                    color: earliest.isNotEmpty
                                        ? R.color.main_1
                                        : R.color.color0xff5E6566,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _ProfileButton(
                          doctorName: doctor.nameForDisplay,
                          onPressed: onProfile,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sessions.isNotEmpty) ...[
                    Text(R.string.booking_doctor_sessions.tr(), style: grey),
                    const SizedBox(height: 8),
                    for (final s in sessions) ...[
                      _SessionRow(
                        session: s,
                        locale: locale,
                        onChoose: () => onSession(s),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ] else if (!hasTime)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(R.string.booking_no_free_time.tr(),
                          style: grey),
                    ),
                  if (hasTime)
                    TextButton(
                      onPressed: onOtherDays,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: R.color.main_1,
                      ),
                      child: Text(
                        R.string.booking_doctor_other_days.tr(),
                        style: R.style.boldNormalStyle
                            .copyWith(color: R.color.main_1),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Xem hồ sơ" (BS2b), right of the price.
class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.doctorName, required this.onPressed});

  final String doctorName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = R.string.booking_doctor_profile_open.tr();
    return Semantics(
      container: true,
      button: true,
      label: '$label $doctorName',
      excludeSemantics: true,
      onTap: onPressed,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.only(left: 12),
          foregroundColor: R.color.main_1,
        ),
        child: Text(
          label,
          style: R.style.boldNormalStyle.copyWith(color: R.color.main_1),
        ),
      ),
    );
  }
}

class _VisitedBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: R.color.bookingStatusWarningBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        R.string.booking_doctor_visited.tr(),
        style:
            R.style.boldSmallStyle.copyWith(color: R.color.color0xff95682E),
      ),
    );
  }
}

/// "Chiều T5, 16/07 · 5 giờ trống" with its "Chọn".
class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.locale,
    required this.onChoose,
  });

  final BookingDoctorSession session;
  final String locale;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final date = BookingTime.wall(session.date);
    final period = BookingSlotHint.fromSession(session)?.period;
    final title = [
      if (period != null) bookingPeriodLabel(period),
      if (date != null)
        '${bookingShortWeekday(date, locale)}, ${bookingDayMonth(date)}',
    ].join(' ');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: R.color.color0xffECFFFD,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: R.style.boldNormalStyle),
                if (session.availableCount > 0)
                  Text(
                    R.string.booking_doctor_session_slots
                        .tr(args: ['${session.availableCount}']),
                    style: R.style.smallTextStyle
                        .copyWith(color: R.color.color0xff5E6566),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: '${R.string.choose.tr()} $title',
            excludeSemantics: true,
            button: true,
            child: FilledButton(
              onPressed: onChoose,
              style: FilledButton.styleFrom(
                backgroundColor: R.color.main_1,
                foregroundColor: R.color.white,
                minimumSize: const Size(72, 44),
                shape: const StadiumBorder(),
              ),
              child: Text(
                R.string.choose.tr(),
                style: R.style.boldNormalStyle.copyWith(color: R.color.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DoctorListSkeleton extends StatelessWidget {
  const _DoctorListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        BookingCardSkeleton(rows: 1),
        SizedBox(height: 12),
        BookingCardSkeleton(rows: 3),
        SizedBox(height: 12),
        BookingCardSkeleton(rows: 3),
      ],
    );
  }
}
