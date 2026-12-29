import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_payment.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_payment_gateway.dart';

part 'booking_payment_state.dart';

/// Paying for a booked online visit: link → VNPAY → ask the server.
///
/// The app never decides the result (BE doc 22/12): what the gateway
/// returned only sets how long to wait. Every try asks for a new link,
/// since VNPAY refuses one that was cancelled.
class BookingPaymentCubit extends Cubit<BookingPaymentUiState> {
  BookingPaymentCubit(
    this._repository,
    this._gateway,
    this.appointment, {
    this.returnDelay = const Duration(seconds: 3),
    this.pollInterval = const Duration(seconds: 2),
    this.pollLimit = const Duration(seconds: 30),
    this.pendingInterval = const Duration(seconds: 10),
  }) : super(const BookingPaymentOpening());

  final BookingRepository _repository;
  final BookingPaymentGateway _gateway;

  /// Waiting for payment; its `holdExpiresAt` is the deadline.
  final BookingAppointment appointment;

  /// VNPAY tells the server a moment after it lets the user go.
  final Duration returnDelay;
  final Duration pollInterval;
  final Duration pollLimit;

  /// While [BookingPaymentPending] stays on screen.
  final Duration pendingInterval;

  bool _busy = false;
  Timer? _pendingTimer;

  /// Time left to pay; null when the server gave no deadline.
  Duration? get holdLeft =>
      _repository.clock.remainingUntil(appointment.holdExpiresAt);

  /// The first try: opens the gateway over the current screen and completes
  /// once the user is back and there is something to show on the payment
  /// screen, or once this cubit is closed.
  Future<void> start() async {
    final answered = stream.firstWhere((s) => s is! BookingPaymentOpening,
        orElse: () => state);
    unawaited(pay());
    await answered;
  }

  /// Opens the gateway. Also "Thử lại": then the server is asked first, in
  /// case the last try went through after all (paid by QR, then closed).
  Future<void> pay() async {
    if (_busy) return;
    _busy = true;
    _pendingTimer?.cancel();
    final shown = state;
    final retrying = shown is! BookingPaymentOpening;
    try {
      if (retrying) emit(BookingPaymentOpening(shown));
      if (retrying && await _settledAsPaid()) return;
      await _openAndConfirm();
    } finally {
      _busy = false;
    }
  }

  Future<void> _openAndConfirm() async {
    final link = await _repository.paymentLink(appointment.id);
    if (isClosed) return;
    switch (link) {
      case BookingError(:final failure)
          when failure.code == BookingFailure.conflict:
        // No longer waiting for payment: paid meanwhile, or the hold is over.
        await _afterConflict();
        return;
      case BookingError(:final failure):
        emit(BookingPaymentOpenError(failure));
        return;
      case BookingSuccess():
        break;
    }
    final data = link.dataOrNull!;
    final BookingGatewayReturn back;
    try {
      back = await _gateway.open(data.paymentUrl);
    } catch (_) {
      if (!isClosed) emit(const BookingPaymentOpenError());
      return;
    }
    if (isClosed) return;
    switch (back) {
      case BookingGatewayReturn.cancelled:
        // Nothing to wait for; one look, in case it was paid first.
        await _confirm(data.txnRef, delay: Duration.zero, limit: Duration.zero);
      case BookingGatewayReturn.failed:
        await _confirm(data.txnRef, limit: pollInterval * 2);
      case BookingGatewayReturn.success:
      case BookingGatewayReturn.unknown:
        await _confirm(data.txnRef,
            limit: pollLimit, pendingAtTheEnd: true);
    }
  }

  /// Asks until the server settles [txnRef] or [limit] is over.
  Future<void> _confirm(
    String? txnRef, {
    Duration? delay,
    required Duration limit,
    bool pendingAtTheEnd = false,
  }) async {
    emit(const BookingPaymentConfirming());
    await Future<void>.delayed(delay ?? returnDelay);
    final tries = limit.inMilliseconds ~/
            (pollInterval.inMilliseconds > 0 ? pollInterval.inMilliseconds : 1) +
        1;
    for (var i = 0; i < tries; i++) {
      if (i > 0) await Future<void>.delayed(pollInterval);
      if (isClosed) return;
      // A failed request says nothing about the payment: ask again.
      final last = await _lastPayment();
      if (isClosed) return;
      if (last?.result == BookingPaymentResult.paid) {
        await _paid();
        return;
      }
      if (last?.result == BookingPaymentResult.failed &&
          (txnRef == null || last?.txnRef == txnRef)) {
        emit(const BookingPaymentFailed());
        return;
      }
    }
    if (pendingAtTheEnd) {
      emit(const BookingPaymentPending());
      _keepAsking(txnRef);
    } else {
      emit(const BookingPaymentFailed());
    }
  }

  void _keepAsking(String? txnRef) {
    _pendingTimer?.cancel();
    _pendingTimer = Timer.periodic(pendingInterval, (timer) async {
      final last = await _lastPayment();
      if (isClosed || !timer.isActive || state is! BookingPaymentPending) {
        return;
      }
      if (last?.result == BookingPaymentResult.paid) {
        timer.cancel();
        await _paid();
      } else if (last?.result == BookingPaymentResult.failed &&
          (txnRef == null || last?.txnRef == txnRef)) {
        timer.cancel();
        emit(const BookingPaymentFailed());
      }
    });
  }

  Future<BookingLastPayment?> _lastPayment() async =>
      (await _repository.paymentState(appointment.id)).dataOrNull?.lastPayment;

  Future<bool> _settledAsPaid() async {
    final last = await _lastPayment();
    if (isClosed) return true;
    if (last?.result != BookingPaymentResult.paid) return false;
    await _paid();
    return true;
  }

  Future<void> _paid() async {
    final fresh = await _repository.appointment(appointment.id);
    if (isClosed) return;
    // Paid either way; HF9 refetches the appointment when it opens.
    emit(BookingPaymentPaid(fresh.dataOrNull ?? appointment));
  }

  Future<void> _afterConflict() async {
    final result = await _repository.appointment(appointment.id);
    if (isClosed) return;
    switch (result) {
      case BookingError(:final failure):
        emit(BookingPaymentOpenError(failure));
      case BookingSuccess(:final data):
        final booked = data.status.isUpcoming &&
            data.status != BookingAppointmentStatus.waitingPayment;
        emit(booked
            ? BookingPaymentPaid(data)
            : const BookingPaymentHoldExpired());
    }
  }

  /// The countdown of TT1 reached zero.
  Future<void> holdRanOut() async {
    if (_busy || state is! BookingPaymentFailed) return;
    _busy = true;
    try {
      if (await _settledAsPaid()) return;
      emit(const BookingPaymentHoldExpired());
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> close() {
    _pendingTimer?.cancel();
    return super.close();
  }
}
