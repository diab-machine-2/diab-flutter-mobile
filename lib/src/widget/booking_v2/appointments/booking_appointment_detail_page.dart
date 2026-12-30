import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/helper/show_message.dart';

import '../common/booking_button.dart';
import '../common/booking_dashed_line.dart';
import '../common/booking_date_format.dart';
import '../common/booking_date_tile.dart';
import '../common/booking_dialog.dart';
import '../common/booking_info_rows.dart';
import '../common/booking_photo_viewer.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_state_views.dart';
import '../common/booking_status_chip.dart';
import '../common/booking_support_sheet.dart';
import '../doctor/booking_doctor_avatar.dart';
import '../payment/booking_payment_cubit.dart';
import '../payment/booking_payment_page.dart';
import '../review/booking_patient.dart';
import 'booking_appointment_detail_cubit.dart';
import 'booking_appointment_view.dart';
import 'booking_cancel_sheet.dart';
import 'booking_device_calendar.dart';
import 'booking_device_check_page.dart';
import 'booking_hold_countdown.dart';
import 'booking_join_room.dart';
import 'booking_new_booking.dart';
import 'booking_reschedule_page.dart';

/// HF9 for the appointment [id] (list, HF6, notification, deep link).
Route<void> bookingAppointmentRoute(String id,
        {BookingRepository? repository}) =>
    MaterialPageRoute<void>(
      settings: RouteSettings(
          name: NavigatorName.booking_v2_appointment, arguments: {'id': id}),
      builder: (_) =>
          BookingAppointmentDetailPage(id: id, repository: repository),
    );

/// HF9 "Lịch hẹn" and its states: 9 confirmed or waiting, 9d in progress,
/// 9e done, 9f missed, RS6 cancelled.
class BookingAppointmentDetailPage extends StatelessWidget {
  const BookingAppointmentDetailPage(
      {super.key, required this.id, this.repository});

  final String id;

  /// Defaults to the shared [BookingRepository.instance].
  final BookingRepository? repository;

  @override
  Widget build(BuildContext context) {
    final repository = this.repository ?? BookingRepository.instance;
    return BlocProvider(
      create: (_) => BookingAppointmentDetailCubit(repository, id)..load(),
      child: _DetailView(repository: repository),
    );
  }
}

class _DetailView extends StatefulWidget {
  const _DetailView({required this.repository});

  final BookingRepository repository;

  @override
  State<_DetailView> createState() => _DetailViewState();
}

class _DetailViewState extends State<_DetailView> {
  late final AppLifecycleListener _lifecycle;
  Timer? _recheck;
  late final Timer _roomPoll;

  /// Set while VNPAY is opening or open.
  BookingPaymentCubit? _payment;

  BookingRepository get _repository => widget.repository;
  BookingAppointmentDetailCubit get _cubit =>
      context.read<BookingAppointmentDetailCubit>();

  @override
  void initState() {
    super.initState();
    // The clinic may have moved it on (Đang khám, Đã khám) meanwhile.
    _lifecycle = AppLifecycleListener(onResume: () => _cubit.load());
    _roomPoll = Timer.periodic(bookingRoomPollInterval, (_) => _pollRoom());
    _loadConfig();
  }

  /// Hotline and cancel reasons, when opened before anything else.
  Future<void> _loadConfig() async {
    if (_repository.cachedBootstrap != null) return;
    await _repository.bootstrap();
    if (mounted) setState(() {});
  }

  /// Lights "Vào phòng khám" up without the user pulling to refresh. Only
  /// while this page is what the user looks at.
  void _pollRoom() {
    final state = _cubit.state;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (state is! BookingAppointmentDetailLoaded ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed) ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !isWaitingForBookingRoom(state.appointment, _repository.clock)) {
      return;
    }
    _cubit.load();
  }

  /// The server may give the time back a moment after the app's clock says so.
  void _onHoldOver() {
    setState(() {});
    _cubit.load();
    _recheck = Timer(const Duration(seconds: 5), () => _cubit.load());
  }

  @override
  void dispose() {
    _payment?.close();
    _recheck?.cancel();
    _roomPoll.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _toast(String message) {
    Message.showToastMessage(context, message);
    // The toast waits for the next frame, and an idle page draws none.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// A change or cancellation came back.
  void _finished(BookingResult<BookingAppointment>? result, String done) {
    if (!mounted || result == null) return;
    switch (result) {
      case BookingSuccess(:final data):
        _cubit.show(data);
        _toast(done);
      case BookingError(:final failure):
        // Too late, or changed meanwhile: say so and show where it stands.
        _toast(failure.displayMessage);
        _cubit.load();
    }
  }

  Future<void> _cancel(BookingAppointment a) async {
    final result = await showBookingCancelSheet(context,
        appointment: a, repository: _repository);
    _finished(result, R.string.booking_cancel_done.tr());
  }

  Future<void> _reschedule(BookingAppointment a) async {
    final result =
        await Navigator.of(context).push<BookingResult<BookingAppointment>>(
      MaterialPageRoute(
        builder: (_) =>
            BookingReschedulePage(appointment: a, repository: _repository),
      ),
    );
    _finished(result, R.string.booking_change_done.tr());
  }

  /// VNPAY opens over this screen; the payment screens come after it.
  Future<void> _pay(BookingAppointment a) async {
    if (_payment != null) return;
    final payment = newBookingPayment(_repository, a);
    setState(() => _payment = payment);
    await payment.start();
    if (!mounted) return;
    // The payment page closes it from here on.
    setState(() => _payment = null);
    await Navigator.of(context, rootNavigator: true)
        .push(bookingPaymentRoute(payment, repository: _repository));
    if (mounted) _cubit.load();
  }

  Future<void> _addToCalendar(BookingAppointment a) async {
    final opened = await addBookingToCalendar(a);
    if (!opened && mounted) _toast(R.string.booking_calendar_failed.tr());
  }

  void _support() {
    final state = _cubit.state;
    final online = state is BookingAppointmentDetailLoaded &&
        state.appointment.isOnline;
    showBookingSupportSheet(
      context,
      config: _repository.cachedBootstrap?.config,
      message:
          online ? R.string.booking_support_message_online.tr() : null,
    );
  }

  /// Zoom closes by itself without a word when it turns someone away.
  void _joinFailed() {
    if (!mounted) return;
    showBookingConfirmDialog(
      context,
      title: R.string.booking_join_room_failed_title.tr(),
      message: R.string.booking_join_room_failed_message.tr(),
      confirmLabel: R.string.booking_understood.tr(),
    );
  }

  /// Nothing left to pay for, even while the server still says "waiting".
  bool _isHoldOver(BookingAppointment a) =>
      a.status == BookingAppointmentStatus.waitingPayment &&
      _repository.clock.remainingUntil(a.holdExpiresAt) == Duration.zero;

  /// The server says what is still allowed; the app only picks the buttons.
  Widget? _bottom(BookingAppointment a) {
    if (a.status == BookingAppointmentStatus.inProgress) return null;
    if (a.status == BookingAppointmentStatus.unknown) return null;
    if (!a.status.isUpcoming || _isHoldOver(a)) {
      return BookingButton(
        label: R.string.booking_new.tr(),
        onPressed: () =>
            openNewBooking(context,
            mode: a.mode ?? BookingMode.offline, repository: _repository),
      );
    }
    if (a.actionLocked) {
      return BookingButton(
        label: R.string.contact.tr(),
        variant: BookingButtonVariant.outline,
        onPressed: _support,
      );
    }
    final main = a.status == BookingAppointmentStatus.waitingPayment
        ? BookingButton(
            label: R.string.booking_payment_title.tr(),
            loading: _payment != null,
            onPressed: () => _pay(a),
          )
        : a.canReschedule
            ? BookingButton(
                label: R.string.change_booking.tr(),
                onPressed: () => _reschedule(a),
              )
            : null;
    final cancel = a.canCancel
        ? BookingButton(
            label: R.string.booking_cancel_action.tr(),
            variant: BookingButtonVariant.outlineDanger,
            // Not while it is being paid.
            onPressed: _payment == null ? () => _cancel(a) : null,
          )
        : null;
    if (main == null || cancel == null) return main ?? cancel;
    return Row(
      children: [
        Expanded(flex: 3, child: cancel),
        const SizedBox(width: 12),
        Expanded(flex: 7, child: main),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingAppointmentDetailCubit>().state;
    final config = _repository.cachedBootstrap?.config;
    return BookingScaffold(
      title: R.string.benefit_calendar.tr(),
      backgroundColor: R.color.white,
      onBack: () => Navigator.of(context).pop(),
      onSupport: _support,
      bottom: state is BookingAppointmentDetailLoaded
          ? _bottom(state.appointment)
          : null,
      body: switch (state) {
        BookingAppointmentDetailLoading() => const _DetailSkeleton(),
        BookingAppointmentDetailError(:final failure)
            when failure.code == BookingFailure.otherPhone =>
          BookingEmptyView(
            icon: Icons.phonelink_lock_outlined,
            title: R.string.booking_other_phone_title.tr(),
            message: failure.displayMessage,
          ),
        BookingAppointmentDetailError(:final failure) =>
          BookingErrorView(failure: failure, onRetry: _cubit.retry),
        BookingAppointmentDetailLoaded(
          :final appointment,
          :final refreshFailure
        ) =>
          RefreshIndicator(
            color: R.color.accentColor,
            onRefresh: _cubit.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                if (refreshFailure != null) ...[
                  BookingErrorBanner(message: refreshFailure.displayMessage),
                  const SizedBox(height: 16),
                ],
                _Header(
                  appointment: appointment,
                  onAddToCalendar: () => _addToCalendar(appointment),
                ),
                const SizedBox(height: 20),
                const BookingDashedLine(),
                const SizedBox(height: 20),
                ..._body(appointment, config),
              ],
            ),
          ),
      },
    );
  }

  List<Widget> _body(BookingAppointment a, BookingConfig? config) {
    final hold = a.status == BookingAppointmentStatus.waitingPayment
        ? a.holdExpiresAt
        : null;
    final notice = _Notice.of(a, bookingHotline(config));
    final doctor = a.cardDoctor;
    final minutes = a.minutes;
    final cost = [
      if (a.price > 0)
        bookingPrice(a.price)
      else if (a.benefit != null)
        R.string.booking_free.tr(),
      if (minutes != null)
        R.string.booking_doctor_minutes.tr(args: ['$minutes']),
    ].join(' · ');
    final before = a.status.isUpcoming &&
        a.status != BookingAppointmentStatus.inProgress;
    final phone = a.patient?.phone ?? '';
    final name = a.patient?.fullName ?? '';
    final hasReason =
        (a.note ?? '').trim().isNotEmpty || a.attachments.isNotEmpty;
    return [
      if (hold != null) ...[
        BookingHoldCountdown(
            clock: _repository.clock,
            deadline: hold,
            onExpired: _onHoldOver),
        const SizedBox(height: 20),
      ],
      if (notice != null) ...[notice, const SizedBox(height: 20)],
      if (a.isOnline)
        BookingInfoRow(
          leading: BookingOnlineClinicLogo(
              name: a.clinic?.name, logoUrl: a.clinic?.logoUrl),
          title: a.clinic?.name ?? '',
          titleColor: R.color.accentColor,
          // Also while "Đang khám": the call dropped, or a late start.
          below: a.status.isUpcoming &&
                  a.status != BookingAppointmentStatus.waitingPayment
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BookingJoinRoom(video: a.video, onJoinFailed: _joinFailed),
                    BookingDeviceCheckLink(config: config),
                  ],
                )
              : null,
        )
      else
        BookingPlaceRow(
          label: R.string.booking_review_place.tr(),
          clinicName: a.clinic?.name,
          branch: a.mapBranch,
          showMap: before,
        ),
      const SizedBox(height: 28),
      BookingInfoRow(
        leading: doctor == null
            ? const BookingRoundIcon(Icons.medical_services_outlined)
            : BookingDoctorAvatar(doctor: doctor, size: 40),
        label: R.string.booking_review_doctor.tr(),
        title: doctor?.nameForDisplay ??
            // Never assigned one and over: nothing to announce any more.
            (a.status.isUpcoming
                ? R.string.booking_doctor_let_diab_desc.tr()
                : R.string.booking_doctor_let_diab.tr()),
        lines: [a.doctor?.specialtiesText ?? ''],
        strongLine: cost.isEmpty ? null : cost,
        below: a.benefit?.name == null
            ? null
            : Text(
                R.string.booking_benefit_used.tr(args: [a.benefit!.name!]),
                style: R.style.smallTextStyle.neutral3,
              ),
      ),
      const SizedBox(height: 28),
      BookingInfoRow(
        leading: const BookingRoundIcon(Icons.person_outline),
        label: R.string.booking_review_patient.tr(),
        title: name.isEmpty ? '–' : name,
        lines: [if (phone.isNotEmpty) formatBookingPhone(phone)],
      ),
      if (hasReason) ...[
        const SizedBox(height: 24),
        _ReasonCard(note: a.note?.trim() ?? '', photos: a.attachments),
      ],
    ];
  }
}

/// Date tile, time, status, "Thêm vào lịch", code. Faded once cancelled.
class _Header extends StatelessWidget {
  const _Header({required this.appointment, required this.onAddToCalendar});

  final BookingAppointment appointment;
  final VoidCallback onAddToCalendar;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final at = BookingTime.wall(a.startAt);
    final canAdd = const {
      BookingAppointmentStatus.confirmed,
      BookingAppointmentStatus.waitingConfirm,
      BookingAppointmentStatus.waitingDoctor,
    }.contains(a.status);
    return Opacity(
      opacity: a.status.isCancelled ? 0.5 : 1,
      child: Row(
        children: [
          if (at != null) ...[
            BookingDateTile(date: at),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    bookingTimeRange(a.startAt, a.endAt),
                    style: R.style.boldXXLargeStyle.copyWith(
                        color: R.color.accentColor, fontSize: 30, height: 1.3),
                  ),
                ),
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    BookingStatusChip(
                        status: a.status, serverLabel: a.statusLabel),
                    if (canAdd)
                      TextButton(
                        onPressed: onAddToCalendar,
                        style: TextButton.styleFrom(
                          foregroundColor: R.color.accentColor,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          R.string.booking_add_to_calendar.tr(),
                          style: R.style.boldNormalStyle
                              .copyWith(color: R.color.accentColor),
                        ),
                      )
                    else
                      const SizedBox(height: 36),
                  ],
                ),
                if ((a.code ?? '').isNotEmpty)
                  Text(
                    R.string.booking_code.tr(args: [a.code!]),
                    style: R.style.smallTextStyle.neutral3,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The coloured box of 9d, 9e and 9f.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.message,
    required this.color,
    required this.background,
  });

  final String title;
  final String message;
  final Color color;
  final Color background;

  static _Notice? of(BookingAppointment a, String hotline) {
    final (String title, String message)? text = switch (a.status) {
      BookingAppointmentStatus.inProgress => (
          R.string.booking_notice_in_progress.tr(),
          a.isOnline
              ? R.string.booking_notice_in_progress_online.tr(args: [hotline])
              : R.string.booking_notice_in_progress_offline.tr(args: [hotline]),
        ),
      BookingAppointmentStatus.completed => (
          R.string.booking_notice_completed.tr(),
          R.string.booking_notice_completed_message.tr(),
        ),
      BookingAppointmentStatus.noShow => (
          R.string.booking_notice_no_show.tr(),
          R.string.booking_notice_no_show_message.tr(),
        ),
      _ => null,
    };
    if (text == null) return null;
    final completed = a.status == BookingAppointmentStatus.completed;
    return _Notice(
      title: text.$1,
      message: text.$2,
      // The chip is grey for "Đã khám", its box is green (9e).
      color: completed
          ? R.color.bookingStatusSuccessText
          : a.status.textColor,
      background: completed
          ? R.color.bookingStatusSuccessBg
          : a.status.backgroundColor,
    );
  }

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: R.style.boldNormalStyle.copyWith(color: color)),
            const SizedBox(height: 2),
            Text(message, style: R.style.normalTextStyle),
          ],
        ),
      );
}

/// What was sent with the booking; read only.
class _ReasonCard extends StatelessWidget {
  const _ReasonCard({required this.note, required this.photos});

  final String note;
  final List<BookingAttachment> photos;

  void _open(BuildContext context, int index) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => BookingPhotoGallery(
            count: photos.length,
            initialIndex: index,
            photo: (i, thumb) => _RemotePhoto(photos[i], thumb: thumb),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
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
            R.string.booking_reason_title.tr().toUpperCase(),
            style: R.style.boldNormalStyle.copyWith(
                color: R.color.bookingReasonCardText,
                fontSize: 11,
                letterSpacing: 0.6),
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
                for (final (i, photo) in photos.indexed)
                  Semantics(
                    button: true,
                    label: R.string.booking_photo_view.tr(args: ['${i + 1}']),
                    child: GestureDetector(
                      onTap: () => _open(context, i),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox.square(
                          dimension: 56,
                          child: _RemotePhoto(photo, thumb: true),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Not CachedNetworkImage: these links are signed and short-lived, and the
/// photos (test results) must not stay on disk.
class _RemotePhoto extends StatelessWidget {
  const _RemotePhoto(this.photo, {required this.thumb});

  final BookingAttachment photo;
  final bool thumb;

  @override
  Widget build(BuildContext context) {
    final url = thumb ? photo.thumbUrl ?? photo.url : photo.url;
    final fallback = ColoredBox(
      color: R.color.neutralBg1,
      child: Center(
        child: Icon(Icons.image_outlined, color: R.color.grey, size: 24),
      ),
    );
    if (url == null || url.isEmpty) return fallback;
    return Image.network(
      url,
      fit: thumb ? BoxFit.cover : BoxFit.contain,
      cacheWidth: thumb ? 168 : null,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: R.color.accentColor),
              ),
            ),
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => BookingSkeletonGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          physics: const NeverScrollableScrollPhysics(),
          children: [
            const Row(
              children: [
                BookingSkeleton(width: 72, height: 96, radius: 14),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BookingSkeleton(width: 180, height: 28),
                      SizedBox(height: 10),
                      BookingSkeleton(width: 100, height: 22, radius: 11),
                      SizedBox(height: 10),
                      BookingSkeleton(width: 140, height: 12),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),
            for (var i = 0; i < 3; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 28),
                child: Row(
                  children: [
                    BookingSkeleton(width: 40, height: 40, radius: 20),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BookingSkeleton(width: 80, height: 10),
                          SizedBox(height: 8),
                          BookingSkeleton(width: 200, height: 16),
                          SizedBox(height: 8),
                          BookingSkeleton(width: 160, height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}
