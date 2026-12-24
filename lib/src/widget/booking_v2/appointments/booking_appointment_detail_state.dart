part of 'booking_appointment_detail_cubit.dart';

sealed class BookingAppointmentDetailState {
  const BookingAppointmentDetailState();
}

class BookingAppointmentDetailLoading extends BookingAppointmentDetailState {
  const BookingAppointmentDetailLoading();
}

class BookingAppointmentDetailLoaded extends BookingAppointmentDetailState {
  const BookingAppointmentDetailLoaded(this.appointment, {this.refreshFailure});

  final BookingAppointment appointment;

  /// What is shown is an older copy: the last refresh failed.
  final BookingFailure? refreshFailure;
}

class BookingAppointmentDetailError extends BookingAppointmentDetailState {
  const BookingAppointmentDetailError(this.failure);

  final BookingFailure failure;
}
