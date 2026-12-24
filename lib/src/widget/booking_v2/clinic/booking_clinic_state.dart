part of 'booking_clinic_cubit.dart';

sealed class BookingClinicState {
  const BookingClinicState();
}

/// 2f: nothing cached yet.
class BookingClinicLoading extends BookingClinicState {
  const BookingClinicLoading();
}

class BookingClinicLoaded extends BookingClinicState {
  const BookingClinicLoaded(this.clinics, {this.position});

  final List<BookingClinic> clinics;

  /// The user's position for "Gần bạn" (2g); null until granted.
  final BookingLatLng? position;

  /// A clinic's branches in HF2b order (nearest first when [position] is
  /// known, greyed-out last).
  List<BookingBranchItem> branchesOf(BookingClinic clinic) =>
      sortBranchesNearby(clinic.branches, from: position);

  /// "Chi nhánh gần bạn" instead of "Chi nhánh": some distance is known.
  bool showsDistance(BookingClinic clinic) =>
      position != null && clinic.branches.any((b) => b.hasLocation);
}

class BookingClinicEmpty extends BookingClinicState {
  const BookingClinicEmpty();
}

class BookingClinicError extends BookingClinicState {
  const BookingClinicError(this.failure);

  final BookingFailure failure;
}
