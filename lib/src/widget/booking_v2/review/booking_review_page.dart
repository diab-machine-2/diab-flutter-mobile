import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';
import 'package:medical/src/widget/subscription/phone_validation_helper.dart';

import '../appointments/booking_device_check_page.dart';
import '../booking_v2_flow_page.dart';
import '../common/booking_button.dart';
import '../common/booking_dashed_line.dart';
import '../common/booking_date_format.dart';
import '../common/booking_date_tile.dart';
import '../common/booking_dialog.dart';
import '../common/booking_edit_button.dart';
import '../common/booking_info_rows.dart';
import '../common/booking_photo_viewer.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_state_views.dart';
import '../common/booking_support_sheet.dart';
import '../doctor/booking_doctor_avatar.dart';
import '../flow/booking_flow_cubit.dart';
import '../payment/booking_payment_cubit.dart';
import '../payment/booking_payment_page.dart';
import '../time/booking_slot_view.dart';
import 'booking_benefit_card.dart';
import 'booking_patient.dart';

/// HF5 "Thông tin lịch hẹn" (5b–5f): everything picked, then "Đặt lịch", or
/// "Thanh toán" when a payment step follows.
class BookingReviewPage extends StatefulWidget {
  const BookingReviewPage({
    super.key,
    this.patient = currentBookingPatient,
    this.askPhone = PhoneValidationHelper.showBottomSheetUpdatePhone,
  });

  final BookingPatientInfo Function() patient;

  /// Asks for a phone number for this booking; empty when cancelled.
  final Future<String> Function(BuildContext context) askPhone;

  @override
  State<BookingReviewPage> createState() => _BookingReviewPageState();
}

class _BookingReviewPageState extends State<BookingReviewPage> {
  /// Typed here because the account has no valid number.
  String? _typedPhone;

  /// Why the last try failed (5e).
  BookingFailure? _failure;
  bool _busy = false;

  /// Booked; VNPAY is opening over this screen, or is open.
  BookingPaymentCubit? _payment;

  @override
  void dispose() {
    _payment?.close();
    super.dispose();
  }

  Future<void> _pay(BookingAppointment booked) async {
    final payment = newBookingPayment(
        context.read<BookingFlowCubit>().repository, booked);
    setState(() => _payment = payment);
    await payment.start();
    if (!mounted) return;
    // The payment page closes it from here on.
    setState(() => _payment = null);
    pushBookingStep(context, BookingStep.payment, arguments: payment);
  }

  /// Already booked: leaving gives the payment up, like on its own page.
  Future<void> _leavePayment() async {
    if (await confirmLeaveBookingPayment(context) && mounted) {
      await leaveBookingFlow(context);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    _busy = true;
    try {
      await _book();
    } finally {
      _busy = false;
    }
  }

  Future<void> _book() async {
    final flow = context.read<BookingFlowCubit>();
    final patient = widget.patient();
    if (!isBookingPhoneValid(patient.phone) && _typedPhone == null) {
      final phone = await widget.askPhone(context);
      if (!mounted || phone.isEmpty) return;
      setState(() => _typedPhone = phone);
    }
    setState(() => _failure = null);
    final slot = flow.state.slot;
    final name = patient.name ?? '';
    final result = await flow.submit(
      fullName: name.isEmpty ? null : name,
      phone: isBookingPhoneValid(patient.phone) ? null : _typedPhone,
    );
    if (!mounted || result == null) return;
    switch (result) {
      case BookingSuccess(:final data):
        if (data.status == BookingAppointmentStatus.waitingPayment) {
          await _pay(data);
        } else {
          await finishBooking(context, data);
        }
      case BookingError(:final failure)
          when failure.code == BookingFailure.slotTaken:
        await _slotTaken(slot);
      case BookingError(:final failure)
          when failure.code == BookingFailure.customerOverlap:
        await _overlap(failure, slot);
      case BookingError(:final failure)
          when failure.code == BookingFailure.priceChanged &&
              failure.newPrice != null:
        await _priceChanged(failure.newPrice!);
      case BookingError(:final failure)
          when failure.code == BookingFailure.benefitUnavailable:
        await _benefitLost(failure);
      case BookingError(:final failure):
        setState(() => _failure = failure);
    }
  }

  /// 5c. The time is already cleared: the only way on is to pick another.
  Future<void> _slotTaken(BookingSlot? slot) async {
    final locale = context.locale.languageCode;
    final at = BookingTime.wall(slot?.startAt);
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
    if (mounted) reopenBookingTime(context);
  }

  /// The user is booked elsewhere at that time: trying again cannot help, so
  /// on to another time, starting from the same day.
  Future<void> _overlap(BookingFailure failure, BookingSlot? slot) async {
    await showBookingOverlapDialog(context, failure);
    if (!mounted) return;
    final startAt = slot?.startAt ?? '';
    reopenBookingTime(
      context,
      hint: startAt.length < 10
          ? null
          : BookingSlotHint(date: startAt.substring(0, 10)),
    );
  }

  /// Shows the new price here before the user books again.
  Future<void> _priceChanged(int price) async {
    context.read<BookingFlowCubit>().acceptNewPrice(price);
    await showBookingConfirmDialog(
      context,
      title: R.string.booking_price_changed_title.tr(),
      message: R.string.booking_price_changed_message
          .tr(args: [bookingPrice(price)]),
      confirmLabel: R.string.booking_understood.tr(),
    );
  }

  /// The last use went meanwhile, or the bundle ran out: nothing was booked.
  /// Paying is a new decision, so it is asked.
  Future<void> _benefitLost(BookingFailure failure) async {
    final flow = context.read<BookingFlowCubit>()..benefitLost(failure);
    final pays = await showBookingConfirmDialog(
      context,
      title: R.string.booking_benefit_lost_title.tr(),
      message: R.string.booking_benefit_lost_message
          .tr(args: [bookingPrice(flow.state.displayPrice ?? 0)]),
      cancelLabel: R.string.later.tr(),
      confirmLabel: R.string.booking_benefit_pay.tr(),
    );
    if (pays && mounted) await _book();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookingFlowCubit>();
    final flow = context.watch<BookingFlowCubit>().state;
    final config = cubit.repository.cachedBootstrap?.config;
    final failure = _failure;
    final patient = widget.patient();
    final phone =
        isBookingPhoneValid(patient.phone) ? patient.phone : _typedPhone;
    final pays = flow.stepAfter(BookingStep.review) == BookingStep.payment;
    final branch = flow.branch ??
        flow.clinic?.branchById(flow.slot?.branchId);
    final paying = _payment != null;
    final locked = flow.submitting || paying;
    final page = BookingScaffold(
      title: R.string.booking_review_title.tr(),
      backgroundColor: R.color.white,
      onBack: () => popBookingStep(context),
      onSupport: failure != null
          ? () => showBookingSupportSheet(context, config: config)
          : null,
      bottom: BookingButton(
        label: flow.submitting
            ? R.string.booking_submitting.tr()
            : failure != null
                ? R.string.retry.tr()
                : pays
                    ? R.string.booking_payment_title.tr()
                    : R.string.booking_submit.tr(),
        loading: locked,
        onPressed: flow.canSubmit ? _submit : null,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          if (failure != null) ...[
            BookingErrorBanner(
              message: failure.isOffline
                  ? R.string.booking_submit_offline.tr()
                  : failure.displayMessage,
            ),
            const SizedBox(height: 20),
          ],
          _TimeHeader(flow: flow, locked: locked),
          const SizedBox(height: 20),
          const BookingDashedLine(),
          const SizedBox(height: 20),
          if (flow.mode == BookingMode.offline)
            BookingPlaceRow(
              label: R.string.booking_review_place.tr(),
              clinicName: flow.clinic?.name,
              branch: branch,
            )
          else
            BookingInfoRow(
              leading: BookingOnlineClinicLogo(
                name: flow.clinic?.name,
                logoUrl: flow.clinic?.logoUrl,
              ),
              title: flow.clinic?.name ?? '',
              titleColor: R.color.accentColor,
              below: BookingDeviceCheckLink(config: config),
            ),
          const SizedBox(height: 28),
          _DoctorRow(flow: flow),
          BookingBenefitCard(flow: flow, locked: locked),
          const SizedBox(height: 28),
          BookingInfoRow(
            leading: const BookingRoundIcon(Icons.person_outline),
            label: R.string.booking_review_patient.tr(),
            title: patient.name?.isNotEmpty == true ? patient.name! : '–',
            lines: [
              phone == null
                  ? R.string.booking_review_no_phone.tr()
                  : formatBookingPhone(phone),
            ],
          ),
          if (flow.steps.contains(BookingStep.reason)) ...[
            const SizedBox(height: 24),
            _ReasonCard(
              flow: flow,
              onEdit: locked
                  ? null
                  : () => popToBookingStep(context, BookingStep.reason),
            ),
          ],
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: !paying,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && paying) _leavePayment();
      },
      child: page,
    );
  }
}

class _TimeHeader extends StatelessWidget {
  const _TimeHeader({required this.flow, required this.locked});

  final BookingFlowState flow;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final slot = flow.slot;
    final at = BookingTime.wall(slot?.startAt);
    // Cleared while the "hết chỗ" popup is up (5c).
    if (slot == null || at == null) return const SizedBox(height: 96);
    return Row(
      children: [
        BookingDateTile(date: at),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  bookingTimeRange(slot.startAt, slot.endAt),
                  style: R.style.boldXXLargeStyle.copyWith(
                      color: R.color.accentColor, fontSize: 30, height: 1.3),
                ),
              ),
              const SizedBox(height: 8),
              BookingEditButton(
                showLabel: true,
                onPressed:
                    locked ? null : () => restartBookingFromPlace(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DoctorRow extends StatelessWidget {
  const _DoctorRow({required this.flow});

  final BookingFlowState flow;

  @override
  Widget build(BuildContext context) {
    final doctor = flow.doctor;
    // Not before the benefit is known: 500.000đ turning into "Miễn phí".
    final price = flow.benefitPending ? null : flow.payablePrice;
    final minutes = _minutes();
    final cost = [
      if (price != null)
        flow.usesBenefit && price == 0
            ? R.string.booking_free.tr()
            : bookingPrice(price),
      if (minutes != null)
        R.string.booking_doctor_minutes.tr(args: ['$minutes']),
    ].join(' · ');
    return BookingInfoRow(
      leading: doctor == null
          ? const BookingRoundIcon(Icons.medical_services_outlined)
          : BookingDoctorAvatar(doctor: doctor, size: 40),
      label: R.string.booking_review_doctor.tr(),
      title: doctor?.nameForDisplay ??
          R.string.booking_doctor_let_diab_desc.tr(),
      lines: [if (doctor != null) bookingDoctorSpecialtyLine(doctor)],
      strongLine: cost.isEmpty ? null : cost,
    );
  }

  /// The length of the picked time, else what the doctor or clinic says.
  int? _minutes() {
    final start = BookingTime.wall(flow.slot?.startAt);
    final end = BookingTime.wall(flow.slot?.endAt);
    if (start != null && end != null && end.isAfter(start)) {
      return end.difference(start).inMinutes;
    }
    return flow.doctor?.durationMinutes ?? flow.clinic?.defaultDurationMinutes;
  }
}

/// The yellow card: the note and photos, or the invitation to add them (5f).
class _ReasonCard extends StatelessWidget {
  const _ReasonCard({required this.flow, required this.onEdit});

  final BookingFlowState flow;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final note = flow.note.trim();
    final photos = [
      for (final p in flow.photos)
        if (p.isDone) p,
    ];
    final radius = BorderRadius.circular(12);
    final titleStyle = R.style.boldNormalStyle
        .copyWith(color: R.color.bookingReasonCardText);
    final empty = note.isEmpty && photos.isEmpty;
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: R.color.bookingReasonCardBg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: R.color.bookingReasonCardBorder),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: empty
                ? Row(
                    children: [
                      Expanded(
                        child: Text(
                          R.string.booking_review_add_reason.tr(),
                          style: titleStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: R.color.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: R.color.bookingReasonCardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.image,
                                size: 18, color: R.color.accentColor),
                            const SizedBox(width: 6),
                            Text(R.string.booking_review_photo.tr(),
                                style: titleStyle),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        R.string.booking_reason_title.tr().toUpperCase(),
                        style: titleStyle.copyWith(
                            fontSize: 11, letterSpacing: 0.6),
                      ),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(note, style: R.style.normalTextStyle),
                      ],
                      if (photos.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (i, p) in photos.indexed)
                              Semantics(
                                button: true,
                                label: R.string.booking_photo_view
                                    .tr(args: ['${i + 1}']),
                                child: GestureDetector(
                                  onTap: onEdit == null
                                      ? null
                                      : () => showBookingPhotoViewer(context,
                                          initialId: p.id),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox.square(
                                      dimension: 56,
                                      child: BookingPhotoImage(
                                          photo: p, cacheWidth: 168),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
