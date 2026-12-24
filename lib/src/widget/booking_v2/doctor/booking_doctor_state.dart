part of 'booking_doctor_cubit.dart';

sealed class BookingDoctorState {
  const BookingDoctorState();
}

/// Nothing cached yet: skeleton cards.
class BookingDoctorLoading extends BookingDoctorState {
  const BookingDoctorLoading();
}

class BookingDoctorLoaded extends BookingDoctorState {
  const BookingDoctorLoaded(this.doctors);

  /// In server order.
  final List<BookingDoctor> doctors;
}

/// The clinic lists no doctor for this need ("Để DiaB chọn" may remain).
class BookingDoctorEmpty extends BookingDoctorState {
  const BookingDoctorEmpty();
}

class BookingDoctorError extends BookingDoctorState {
  const BookingDoctorError(this.failure);

  final BookingFailure failure;
}
