part of 'booking_payment_cubit.dart';

sealed class BookingPaymentUiState {
  const BookingPaymentUiState();
}

/// Getting the link, then the gateway is on top.
final class BookingPaymentOpening extends BookingPaymentUiState {
  const BookingPaymentOpening();
}

/// Back from the gateway, asking the server (HF5c). At most ~30 s.
final class BookingPaymentConfirming extends BookingPaymentUiState {
  const BookingPaymentConfirming();
}

/// Still no answer after 30 s: not a failure, the server will settle it.
final class BookingPaymentPending extends BookingPaymentUiState {
  const BookingPaymentPending();
}

/// TT1: not paid, the time is still held.
final class BookingPaymentFailed extends BookingPaymentUiState {
  const BookingPaymentFailed();
}

/// The gateway did not open: no link from the server ([failure]), or the
/// SDK refused (null).
final class BookingPaymentOpenError extends BookingPaymentUiState {
  const BookingPaymentOpenError([this.failure]);

  final BookingFailure? failure;
}

/// The hold ran out unpaid: the time is free again.
final class BookingPaymentHoldExpired extends BookingPaymentUiState {
  const BookingPaymentHoldExpired();
}

final class BookingPaymentPaid extends BookingPaymentUiState {
  const BookingPaymentPaid(this.appointment);

  final BookingAppointment appointment;
}
