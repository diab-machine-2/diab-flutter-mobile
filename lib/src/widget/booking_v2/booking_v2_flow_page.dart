import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/base/custom_appbar.dart';

import 'appointments/booking_appointment_detail_page.dart';
import 'clinic/booking_clinic_page.dart';
import 'common/booking_dialog.dart';
import 'common/booking_skeleton.dart';
import 'doctor/booking_doctor_page.dart';
import 'flow/booking_flow_cubit.dart';
import 'need/booking_need_page.dart';
import 'payment/booking_payment_cubit.dart';
import 'payment/booking_payment_page.dart';
import 'reason/booking_reason_page.dart';
import 'review/booking_done_dialog.dart';
import 'review/booking_review_page.dart';
import 'time/booking_slot_view.dart';
import 'time/booking_time_page.dart';

/// A new flow from HF1, for screens that already hold a [repository].
Route<void> bookingFlowRoute(BookingMode mode,
        {BookingRepository? repository}) =>
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: NavigatorName.booking_v2),
      builder: (_) => BookingV2FlowPage(mode: mode, repository: repository),
    );

/// Root of the new booking flow (route `NavigatorName.booking_v2`).
///
/// Provides one [BookingFlowCubit] to every step and runs the steps in a
/// nested [Navigator], so the choices live exactly as long as the flow and
/// system back walks the steps before leaving it.
class BookingV2FlowPage extends StatefulWidget {
  const BookingV2FlowPage({
    Key? key,
    required this.mode,
    this.specialtyId,
    this.specialtyNames = const [],
    this.clinicId,
    this.entryCheck,
    this.repository,
  }) : super(key: key);

  /// Online or offline, fixed by the entry point: Figma has no screen to
  /// pick it, both happy flows start at HF1 (Nhu cầu khám).
  final BookingMode mode;

  /// Set when opened from a specialty or clinic page: that step is skipped.
  final String? specialtyId;
  final String? clinicId;

  /// The specialty by name, from an entry point without its id (a benefit).
  final List<String> specialtyNames;

  /// See [BookingFlowCubit.entryAllowed].
  final Future<bool>? entryCheck;

  /// Defaults to the shared [BookingRepository.instance]; tests pass their own.
  final BookingRepository? repository;

  @override
  State<BookingV2FlowPage> createState() => _BookingV2FlowPageState();
}

class _BookingV2FlowPageState extends State<BookingV2FlowPage> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final BookingFlowCubit _cubit;
  late Future<void> _started;

  /// An entry point's specialty or clinic decides the first screen, so it has
  /// to be known first. Without one the flow opens at once.
  bool get _waitsForEntry =>
      widget.specialtyId != null ||
      widget.specialtyNames.isNotEmpty ||
      widget.clinicId != null;

  @override
  void initState() {
    super.initState();
    final repository = widget.repository ?? BookingRepository.instance;
    // Normally already warm from Home; cheap when it is.
    repository.warmUp();
    _cubit = BookingFlowCubit(repository, entryCheck: widget.entryCheck);
    _started = _cubit.start(
      widget.mode,
      specialtyId: widget.specialtyId,
      specialtyNames: widget.specialtyNames,
      clinicId: widget.clinicId,
    );
    if (!_waitsForEntry) {
      _followFirstScreen(_cubit.state.firstScreen);
    } else {
      // HF1, which waits for the entry point's check, may be skipped.
      _started = Future.wait([_started, _cubit.entryAllowed]);
    }
  }

  /// HF1 is on screen before the server's flow is known. When that flow starts
  /// at another step, go there, unless the user has already moved on.
  Future<void> _followFirstScreen(BookingStep opened) async {
    await _started;
    if (!mounted || _cubit.state.firstScreen == opened) return;
    if (!await _cubit.entryAllowed || !mounted) return;
    final nested = _navigatorKey.currentState;
    if (nested == null || nested.canPop() || _cubit.state.specialty != null) {
      return;
    }
    nested.pushReplacementNamed(_cubit.state.firstScreen.name);
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Route<void> _route(RouteSettings settings) {
    final step = BookingStep.fromApi(settings.name) ?? BookingStep.need;
    Widget page(BuildContext _) => BookingStepGuard(
        child: bookingV2StepPage(step, arguments: settings.arguments));
    return step == BookingStep.payment
        ? bookingInstantRoute(page, settings: settings)
        : MaterialPageRoute(settings: settings, builder: page);
  }

  Widget _steps() => Navigator(
        key: _navigatorKey,
        onGenerateInitialRoutes: (_, __) => [
          _route(RouteSettings(name: _cubit.state.firstScreen.name)),
        ],
        onGenerateRoute: _route,
      );

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      // Not NavigatorPopHandler: back at the first step may need to ask
      // before leaving (screen 10), which it cannot do.
      child: PopScope<Object?>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final nested = _navigatorKey.currentContext;
          if (nested != null) {
            popBookingStep(nested);
          } else {
            // Still starting: nothing entered yet, just leave.
            Navigator.of(context).pop();
          }
        },
        child: _waitsForEntry
            ? FutureBuilder<void>(
                future: _started,
                builder: (context, snapshot) =>
                    snapshot.connectionState == ConnectionState.done
                        ? _steps()
                        : const _BookingStartingPage(),
              )
            : _steps(),
      ),
    );
  }
}

/// Blocks the swipe-back gesture of a step while the booking is being sent
/// (5d). The gesture belongs to the nested route, so neither the flow's own
/// [PopScope] nor [popBookingStep] sees it.
class BookingStepGuard extends StatelessWidget {
  const BookingStepGuard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<BookingFlowCubit, BookingFlowState, bool>(
      selector: (state) => state.submitting,
      builder: (_, submitting) =>
          PopScope<Object?>(canPop: !submitting, child: child),
    );
  }
}

/// Shows its page at once: what is under VNPAY must not slide away when VNPAY
/// closes.
Route<void> bookingInstantRoute(WidgetBuilder builder,
        {RouteSettings? settings}) =>
    PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, __) => builder(context),
    );

/// Opens [step] inside the flow's navigator (only steps that are screens).
/// [arguments] reach the page (HF3 takes the session picked on HF2c).
void pushBookingStep(BuildContext context, BookingStep step,
    {Object? arguments}) {
  // `branch` opens HF2 when the server skipped the clinic pick.
  assert(step.isScreen || step == BookingStep.branch, '$step is not a screen');
  Navigator.of(context).pushNamed(step.name, arguments: arguments);
}

/// Back from a step: the previous step, or out of the flow from the first
/// one. Ignored while the booking is being sent (5d). Going back a step
/// keeps every choice, so only leaving the flow asks first, and only when
/// there is something to lose (screen 10).
Future<void> popBookingStep(BuildContext context) async {
  final cubit = context.read<BookingFlowCubit>();
  if (cubit.state.submitting) return;
  final flowNavigator = Navigator.of(context);
  if (flowNavigator.canPop()) {
    // Not pop: the payment step answers back itself (PopScope).
    await flowNavigator.maybePop();
    return;
  }
  await leaveBookingFlow(context);
}

/// Closes the whole flow (back on the first step, or a close button),
/// asking first when the user has entered something.
Future<void> leaveBookingFlow(BuildContext context) async {
  final cubit = context.read<BookingFlowCubit>();
  if (cubit.state.submitting) return;
  final rootNavigator = Navigator.of(context, rootNavigator: true);
  if (cubit.state.hasInput && !await _confirmLeave(context)) return;
  rootNavigator.pop();
}

/// "Sửa" / pen icon on HF5: start again from the clinic/branch step,
/// keeping the need, note and photos ([BookingFlowCubit.restartFromPlace]).
void restartBookingFromPlace(BuildContext context) {
  final cubit = context.read<BookingFlowCubit>();
  if (cubit.state.submitting) return;
  cubit.restartFromPlace();
  final flowNavigator = Navigator.of(context);
  String? reached;
  flowNavigator.popUntil((route) {
    reached = route.settings.name;
    return route.isFirst ||
        reached == BookingStep.clinic.name ||
        // HF2 opened as the branch pick (no "clinic" step from the server).
        reached == BookingStep.branch.name ||
        reached == BookingStep.need.name;
  });
  if (reached == BookingStep.clinic.name ||
      reached == BookingStep.branch.name) {
    return;
  }
  if (reached == BookingStep.need.name) {
    flowNavigator.pushNamed(BookingStep.clinic.name);
  } else {
    // The flow opened past HF2 (clinic fixed by the entry point).
    flowNavigator.pushReplacementNamed(BookingStep.clinic.name);
  }
}

/// Back to [step] (3c "Chọn bác sĩ khác", 3d "Chọn chi nhánh khác"),
/// keeping every choice made before it. HF2 counts whether it was opened
/// as `clinic` or as `branch`. When [step] is not in the stack (the entry
/// point skipped it), it replaces the current screen.
void popToBookingStep(BuildContext context, BookingStep step) {
  if (context.read<BookingFlowCubit>().state.submitting) return;
  bool isTarget(String? name) =>
      name == step.name ||
      (step == BookingStep.clinic && name == BookingStep.branch.name);
  final flowNavigator = Navigator.of(context);
  var found = false;
  flowNavigator.popUntil((route) {
    found = isTarget(route.settings.name);
    return found || route.isFirst;
  });
  if (!found) flowNavigator.pushNamed(step.name);
}

/// Back to HF3 after the time was lost: taken by someone else (5c) or its
/// hold ran out unpaid. HF3 opens anew, so it lists what is free now.
void reopenBookingTime(BuildContext context, {BookingSlotHint? hint}) {
  context.read<BookingFlowCubit>().releaseTime();
  final flowNavigator = Navigator.of(context);
  var found = false;
  flowNavigator.popUntil((route) {
    found = route.settings.name == BookingStep.time.name;
    return found || route.isFirst;
  });
  if (found) {
    flowNavigator.pushReplacementNamed(BookingStep.time.name, arguments: hint);
  } else {
    flowNavigator.pushNamed(BookingStep.time.name, arguments: hint);
  }
}

/// HF6 over the current step, then out of the flow: "Xem lịch hẹn" opens HF9
/// in its place. [standalone]: paid from HF9, which is right below.
Future<void> finishBooking(
  BuildContext context,
  BookingAppointment appointment, {
  bool standalone = false,
}) async {
  final repository = context.read<BookingFlowCubit>().repository;
  final action =
      await showBookingDoneDialog(context, appointment, canView: true);
  if (!context.mounted) return;
  final root = Navigator.of(context, rootNavigator: true);
  switch (action) {
    case BookingDoneAction.home:
      goHomeFromBooking(context);
    case BookingDoneAction.viewAppointment when !standalone:
      root.pushReplacement(
          bookingAppointmentRoute(appointment.id, repository: repository));
    case BookingDoneAction.close:
    case BookingDoneAction.viewAppointment:
      root.pop();
  }
}

/// Closes the flow and everything between it and the home screen.
void goHomeFromBooking(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).popUntil(
        (route) => route.isFirst || route.settings.name == NavigatorName.tabbar);

/// 3d "Khám tại phòng khám": the same need in the offline flow, from the
/// screen after the need ([BookingFlowCubit.switchModeKeepingNeed]). Moves at
/// once: HF2 shows its skeleton until the offline flow is known.
void switchBookingToOffline(BuildContext context) {
  final cubit = context.read<BookingFlowCubit>();
  if (cubit.state.submitting) return;
  final flowNavigator = Navigator.of(context);
  cubit.switchModeKeepingNeed(BookingMode.offline);
  final pending = cubit.state.flowPending;
  final next = pending
      ? BookingStep.clinic
      : cubit.state.stepAfter(BookingStep.need) ?? BookingStep.clinic;
  final arguments = pending ? const BookingFlowPendingHint() : null;
  String? reached;
  flowNavigator.popUntil((route) {
    reached = route.settings.name;
    return route.isFirst || reached == BookingStep.need.name;
  });
  if (reached == BookingStep.need.name) {
    flowNavigator.pushNamed(next.name, arguments: arguments);
  } else {
    // The need came from the entry point: HF1 is not in the stack.
    flowNavigator.pushReplacementNamed(next.name, arguments: arguments);
  }
}

Future<bool> _confirmLeave(BuildContext context) => showBookingConfirmDialog(
      context,
      title: R.string.booking_leave_title.tr(),
      message: R.string.booking_leave_message.tr(),
      cancelLabel: R.string.booking_leave_stay.tr(),
      confirmLabel: R.string.exit.tr(),
      destructive: true,
    );

/// The page of each step. Later steps replace the placeholders one by one.
Widget bookingV2StepPage(BookingStep step, {Object? arguments}) {
  switch (step) {
    case BookingStep.clinic:
    // Not screens: the location prompt and the branch pick live on HF2.
    case BookingStep.location:
    case BookingStep.branch:
      return arguments is BookingFlowPendingHint
          ? const BookingClinicPendingPage()
          : const BookingClinicPage();
    case BookingStep.need:
      return const BookingNeedPage();
    case BookingStep.doctor:
      return const BookingDoctorPage();
    case BookingStep.time:
      return BookingTimePage(
          hint: arguments is BookingSlotHint ? arguments : null);
    case BookingStep.reason:
      return const BookingReasonPage();
    case BookingStep.review:
      return const BookingReviewPage();
    case BookingStep.payment:
      // Only HF5 opens it, with the payment it started.
      return arguments is BookingPaymentCubit
          ? BookingPaymentPage(payment: arguments)
          : const BookingReviewPage();
  }
}

/// Shown only while an entry point's specialty/clinic is fetched; without one
/// the flow opens straight at its first step.
class _BookingStartingPage extends StatelessWidget {
  const _BookingStartingPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: R.color.backgroundColorNew,
      appBar: CustomAppBar(
        title: Text(R.string.book_medical_appointment.tr()),
        leadingIcon: IconButton(
          icon: Icon(Icons.arrow_back, color: R.color.white),
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
      ),
      body: BookingSkeletonGroup(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: const [
            BookingCardSkeleton(rows: 3),
            SizedBox(height: 12),
            BookingCardSkeleton(rows: 1),
          ],
        ),
      ),
    );
  }
}
