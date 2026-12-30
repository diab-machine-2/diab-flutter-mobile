import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

part 'booking_doctor_state.dart';

/// HF2c: every doctor of the chosen clinic (and branch, offline), not
/// narrowed to the chosen need: the clinic treats it, so any of its doctors
/// can be booked. Paints the cached list at once and refreshes it; the
/// skeleton shows only on a cold cache.
class BookingDoctorCubit extends Cubit<BookingDoctorState> {
  BookingDoctorCubit(
    this._repository, {
    required this.clinicId,
    required this.mode,
    this.branchId,
  }) : super(const BookingDoctorLoading());

  final BookingRepository _repository;
  final String? clinicId;
  final BookingMode? mode;
  final String? branchId;

  Future<void> load({bool force = false}) async {
    final cached = force
        ? null
        : _repository.peekDoctors(
            clinicId: clinicId,
            mode: mode,
            branchId: branchId,
          );
    if (cached != null && cached.isNotEmpty) {
      emit(BookingDoctorLoaded(cached));
    }

    final result = await _repository.doctors(
      clinicId: clinicId,
      mode: mode,
      branchId: branchId,
      force: force,
    );
    if (isClosed) return;
    switch (result) {
      case BookingSuccess(:final data):
        emit(data.isEmpty
            ? const BookingDoctorEmpty()
            : BookingDoctorLoaded(List.unmodifiable(data)));
      case BookingError(:final failure):
        // Keep a list already on screen: the user can still pick from it.
        if (state is! BookingDoctorLoaded) emit(BookingDoctorError(failure));
    }
  }

  /// "Thử lại" on the error view.
  Future<void> retry() async {
    emit(const BookingDoctorLoading());
    await load(force: true);
  }
}
