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

import '../booking_v2_flow_page.dart';
import '../common/booking_button.dart';
import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_dialog.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_support_sheet.dart';
import '../flow/booking_flow_cubit.dart';
import 'booking_payment_cubit.dart';
import 'booking_payment_gateway.dart';

/// A payment of [appointment], to [BookingPaymentCubit.start] from the screen
/// that has the "Thanh toán" button: VNPAY opens right over it (PO: HF5b is
/// VNPAY's own page, with no screen before it). Then [BookingPaymentPage] takes
/// it over; until then its creator closes it.
BookingPaymentCubit newBookingPayment(
        BookingRepository repository, BookingAppointment appointment) =>
    BookingPaymentCubit(repository, bookingPaymentGateway(), appointment);

/// What became of [payment], started from HF9.
Route<void> bookingPaymentRoute(
  BookingPaymentCubit payment, {
  required BookingRepository repository,
}) =>
    bookingInstantRoute(
      (_) => BlocProvider(
        create: (_) => BookingFlowCubit(repository),
        child: BookingPaymentPage(payment: payment, standalone: true),
      ),
    );

/// Asks before giving up a payment while the time is held.
Future<bool> confirmLeaveBookingPayment(BuildContext context) =>
    showBookingConfirmDialog(
      context,
      title: R.string.booking_payment_leave_title.tr(),
      message: R.string.booking_payment_leave_message.tr(),
      cancelLabel: R.string.booking_leave_stay.tr(),
      confirmLabel: R.string.exit.tr(),
      destructive: true,
    );

/// Back from VNPAY: HF5c while the server settles [payment], then HF6 or
/// TT1.
class BookingPaymentPage extends StatelessWidget {
  const BookingPaymentPage({
    super.key,
    required this.payment,
    this.standalone = false,
  });

  /// Already started; closed with this page.
  final BookingPaymentCubit payment;

  /// Opened from HF9 ([bookingPaymentRoute]) instead of the booking flow:
  /// there is no earlier step to go back to.
  final bool standalone;

  @override
  Widget build(BuildContext context) => BlocProvider(
        // Not lazy: it must be closed even when never read.
        lazy: false,
        create: (_) => payment,
        child: _BookingPaymentView(standalone: standalone),
      );
}

class _BookingPaymentView extends StatefulWidget {
  const _BookingPaymentView({required this.standalone});

  final bool standalone;

  @override
  State<_BookingPaymentView> createState() => _BookingPaymentViewState();
}

class _BookingPaymentViewState extends State<_BookingPaymentView> {
  bool get standalone => widget.standalone;

  @override
  void initState() {
    super.initState();
    // Found paid before the gateway even opened: no change to listen for.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.read<BookingPaymentCubit>().state;
      if (state is BookingPaymentPaid) _finish(state);
    });
  }

  bool _finished = false;

  void _finish(BookingPaymentPaid state) {
    if (_finished) return;
    _finished = true;
    finishBooking(context, state.appointment, standalone: standalone);
  }

  /// The held time is lost. In the flow: pick another one, every other
  /// choice kept. From HF9: a new booking.
  void _rebook(BuildContext context) {
    if (!standalone) {
      reopenBookingTime(context);
      return;
    }
    final mode = context.read<BookingPaymentCubit>().appointment.mode;
    Navigator.of(context, rootNavigator: true).pushReplacement(
      bookingFlowRoute(mode ?? BookingMode.online,
          repository: context.read<BookingFlowCubit>().repository),
    );
  }

  /// Back: ignored while the payment is being confirmed ("chặn thoát nhầm"),
  /// asks while the time is held, leaves the flow (the appointment stays in
  /// the list either way).
  Future<void> _back(BuildContext context) async {
    final state = context.read<BookingPaymentCubit>().state;
    switch (state) {
      case BookingPaymentConfirming():
      case BookingPaymentPaid():
        return;
      case BookingPaymentHoldExpired():
        if (standalone) {
          await leaveBookingFlow(context);
        } else {
          reopenBookingTime(context);
        }
        return;
      case BookingPaymentPending():
        await leaveBookingFlow(context);
        return;
      case BookingPaymentOpening():
      case BookingPaymentFailed():
      case BookingPaymentOpenError():
        final leave = await confirmLeaveBookingPayment(context);
        if (leave && context.mounted) await leaveBookingFlow(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookingPaymentCubit>();
    final config =
        context.read<BookingFlowCubit>().repository.cachedBootstrap?.config;
    final start = BookingTime.wall(cubit.appointment.startAt);
    final hour = start == null ? '' : bookingHour(start);
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(context);
      },
      child: BlocConsumer<BookingPaymentCubit, BookingPaymentUiState>(
        listener: (context, state) {
          if (state is BookingPaymentPaid) _finish(state);
        },
        builder: (context, state) {
          final opening = state is BookingPaymentOpening;
          final retry = BookingButton(
            label: R.string.retry.tr(),
            loading: opening,
            onPressed: cubit.pay,
          );
          final (Widget body, Widget? bottom) =
              switch (opening ? state.previous ?? state : state) {
            // Never shown: this page opens once the first try is over.
            BookingPaymentOpening() => (const SizedBox.shrink(), null),
            BookingPaymentConfirming() => (
                _Processing(
                  title: R.string.booking_payment_holding.tr(),
                  activeStep: 1,
                ),
                null
              ),
            BookingPaymentPaid() => (
                _Processing(
                  title: R.string.booking_payment_holding.tr(),
                  activeStep: 2,
                ),
                null
              ),
            BookingPaymentPending() => (
                _Result(
                  icon: Icons.hourglass_top_rounded,
                  color: R.color.color0xffE5B440,
                  title: R.string.booking_payment_step_confirming.tr(),
                  message: R.string.booking_payment_pending_message.tr(),
                ),
                BookingButton(
                  label: R.string.back_home_page.tr(),
                  onPressed: () => goHomeFromBooking(context),
                )
              ),
            BookingPaymentFailed() => (
                _Result(
                  icon: Icons.close_rounded,
                  color: R.color.attentionText,
                  title: R.string.booking_payment_failed_title.tr(),
                  message: R.string.booking_payment_failed_message.tr(),
                  countdown: cubit.appointment.holdExpiresAt == null
                      ? null
                      : _HoldCountdown(hour: hour),
                ),
                retry
              ),
            BookingPaymentOpenError(:final failure) => (
                _Result(
                  icon: Icons.priority_high_rounded,
                  color: R.color.attentionText,
                  title: R.string.booking_payment_open_error.tr(),
                  message: failure?.code == BookingFailure.tooManyHolds
                      // 429 here means "too many links", not "too many
                      // holds" as when booking.
                      ? R.string.booking_payment_too_fast.tr()
                      : failure?.displayMessage ??
                          R.string.booking_payment_failed_message.tr(),
                ),
                switch (failure?.retryAfterSeconds) {
                  final seconds? when !opening =>
                    _LockedRetry(seconds: seconds, onRetry: cubit.pay),
                  _ => retry,
                }
              ),
            BookingPaymentHoldExpired() => (
                _Result(
                  icon: Icons.timer_off_outlined,
                  color: R.color.color0xffE5B440,
                  title: R.string.booking_payment_expired_title.tr(),
                  message: R.string.booking_payment_expired_message
                      .tr(args: [hour]),
                ),
                BookingButton(
                  label: R.string.booking_payment_rebook.tr(),
                  onPressed: () => _rebook(context),
                )
              ),
          };
          final canAskForHelp =
              state is! BookingPaymentConfirming && state is! BookingPaymentPaid;
          return BookingScaffold(
            title: R.string.booking_payment_title.tr(),
            onBack: () => _back(context),
            onSupport: canAskForHelp
                ? () => showBookingSupportSheet(context, config: config)
                : null,
            bottom: bottom,
            body: body,
          );
        },
      ),
    );
  }
}

/// "Thử lại" after too many payment links: locked for as long as the server
/// asks, counting down.
class _LockedRetry extends StatefulWidget {
  const _LockedRetry({required this.seconds, required this.onRetry});

  final int seconds;
  final VoidCallback onRetry;

  @override
  State<_LockedRetry> createState() => _LockedRetryState();
}

class _LockedRetryState extends State<_LockedRetry> {
  late int _left = widget.seconds;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _left--);
      if (_left <= 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BookingButton(
        label: _left > 0
            ? R.string.booking_retry_in.tr(args: ['$_left'])
            : R.string.retry.tr(),
        onPressed: _left > 0 ? null : widget.onRetry,
      );
}

/// HF5c: rings around the calendar; the steps from [activeStep] on are
/// still to come.
class _Processing extends StatelessWidget {
  const _Processing({required this.title, required this.activeStep});

  final String title;
  final int activeStep;

  @override
  Widget build(BuildContext context) {
    final steps = [
      R.string.booking_payment_step_received.tr(),
      R.string.booking_payment_step_confirming.tr(),
      R.string.booking_payment_step_room.tr(),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 60, 24, 24),
      child: Column(
        children: [
          const _PulsingCalendar(),
          const SizedBox(height: 28),
          Semantics(
            liveRegion: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: R.style.boldXXLargeStyle,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            R.string.booking_payment_wait.tr(),
            textAlign: TextAlign.center,
            style: R.style.normalTextStyle.neutral3,
          ),
          const SizedBox(height: 24),
          BookingCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                for (final (i, step) in steps.indexed) ...[
                  if (i > 0) const SizedBox(height: 18),
                  _StepLine(
                    label: step,
                    done: i < activeStep,
                    active: i == activeStep,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine(
      {required this.label, required this.done, required this.active});

  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Widget mark = done
        ? Icon(Icons.check_circle, size: 24, color: R.color.accentColor)
        : Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color:
                    active ? R.color.accentColor : R.color.color0xffDADEDF,
                width: 2,
              ),
            ),
            child: active
                ? Center(
                    child: CircleAvatar(
                      radius: 5,
                      backgroundColor: R.color.color0xffE5B440,
                    ),
                  )
                : null,
          );
    return Row(
      children: [
        mark,
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: active
                ? R.style.boldNormalStyle.copyWith(fontSize: 15)
                : done
                    ? R.style.normalTextStyle.copyWith(fontSize: 15)
                    : R.style.normalTextStyle.neutral3.copyWith(fontSize: 15),
          ),
        ),
      ],
    );
  }
}

class _PulsingCalendar extends StatefulWidget {
  const _PulsingCalendar();

  @override
  State<_PulsingCalendar> createState() => _PulsingCalendarState();
}

class _PulsingCalendarState extends State<_PulsingCalendar>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget ring(double size, Color color, {Widget? child}) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: child,
        );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 164,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ScaleTransition(
              scale: Tween(begin: 0.86, end: 1.0).animate(
                  CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
              child: ring(
                  164,
                  R.color.homeShortcutCircleBorder.withValues(alpha: 0.5)),
            ),
            ring(128, R.color.homeShortcutCircleBorder),
            ring(
              92,
              R.color.white,
              child: Icon(Icons.calendar_month_rounded,
                  size: 48, color: R.color.accentColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// A finished try: icon, title, message, and the time left when it matters.
class _Result extends StatelessWidget {
  const _Result({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    this.countdown,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  /// Takes the place of [message].
  final Widget? countdown;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: color,
              child: Icon(icon, size: 38, color: R.color.white),
            ),
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: R.style.boldXLargeStyle,
              ),
            ),
            const SizedBox(height: 10),
            countdown ??
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: R.style.normalTextStyle.neutral3,
                ),
          ],
        ),
      ),
    );
  }
}

/// "Giờ 13:30 được giữ cho bạn trong 08:42.", against the server's clock.
class _HoldCountdown extends StatefulWidget {
  const _HoldCountdown({required this.hour});

  final String hour;

  @override
  State<_HoldCountdown> createState() => _HoldCountdownState();
}

class _HoldCountdownState extends State<_HoldCountdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    final cubit = context.read<BookingPaymentCubit>();
    if (cubit.holdLeft == Duration.zero) {
      cubit.holdRanOut();
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final left =
        context.read<BookingPaymentCubit>().holdLeft ?? Duration.zero;
    String two(int v) => v.toString().padLeft(2, '0');
    return Text(
      R.string.booking_payment_failed_hold.tr(args: [
        widget.hour,
        '${two(left.inMinutes)}:${two(left.inSeconds % 60)}',
      ]),
      textAlign: TextAlign.center,
      style: R.style.normalTextStyle.neutral3,
    );
  }
}
