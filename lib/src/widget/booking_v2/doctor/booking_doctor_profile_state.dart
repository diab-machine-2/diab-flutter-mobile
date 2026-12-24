part of 'booking_doctor_profile_cubit.dart';

sealed class BookingDoctorProfileState {
  const BookingDoctorProfileState();
}

/// The list already gave the name, photo and price; the rest is on its way.
class BookingDoctorProfileLoading extends BookingDoctorProfileState {
  const BookingDoctorProfileLoading();
}

class BookingDoctorProfileLoaded extends BookingDoctorProfileState {
  const BookingDoctorProfileLoaded(this.doctor);

  final BookingDoctor doctor;
}

class BookingDoctorProfileError extends BookingDoctorProfileState {
  const BookingDoctorProfileError(this.failure);

  final BookingFailure failure;
}
