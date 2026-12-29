part of 'booking_clinic_cubit.dart';

sealed class BookingClinicState {
  const BookingClinicState();
}

/// 2f: nothing cached yet.
class BookingClinicLoading extends BookingClinicState {
  const BookingClinicLoading();
}

class BookingClinicLoaded extends BookingClinicState {
  const BookingClinicLoaded(this.clinics,
      {this.position, this.schedules = const {}});

  final List<BookingClinic> clinics;

  /// The user's position for "Gần bạn" (2g); null until granted.
  final BookingLatLng? position;

  /// By branch id, for the branches [BookingClinicCubit.checkBranches] asked.
  final Map<String, BookingBranchSchedule> schedules;

  /// Some branch of [clinic] has a schedule that could not be loaded.
  bool scheduleFailed(BookingClinic clinic) => clinic.branches
      .any((b) => schedules[b.id] == BookingBranchSchedule.failed);

  /// A clinic's branches in HF2b order (nearest first when [position] is
  /// known, greyed-out last).
  List<BookingBranchItem> branchesOf(BookingClinic clinic) =>
      sortBranchesNearby(clinic.branches,
          from: position, schedules: schedules);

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
