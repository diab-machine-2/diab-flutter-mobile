import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

part 'booking_doctor_profile_state.dart';

/// BS2b: bio, education and languages of one doctor. Paints what the list
/// already returned and refreshes it.
class BookingDoctorProfileCubit extends Cubit<BookingDoctorProfileState> {
  BookingDoctorProfileCubit(this._repository, BookingDoctor listed)
      : _id = listed.id,
        super(_hasDetails(listed)
            ? BookingDoctorProfileLoaded(listed)
            : const BookingDoctorProfileLoading());

  final BookingRepository _repository;
  final String _id;

  static bool _hasDetails(BookingDoctor d) =>
      (d.bio ?? '').trim().isNotEmpty ||
      d.education.isNotEmpty ||
      d.languages.isNotEmpty;

  Future<void> load({bool force = false}) async {
    final result = await _repository.doctor(_id, force: force);
    if (isClosed) return;
    switch (result) {
      case BookingSuccess(:final data):
        emit(BookingDoctorProfileLoaded(data));
      case BookingError(:final failure):
        if (state is! BookingDoctorProfileLoaded) {
          emit(BookingDoctorProfileError(failure));
        }
    }
  }

  /// "Thử lại" on the error view.
  Future<void> retry() async {
    emit(const BookingDoctorProfileLoading());
    await load(force: true);
  }
}
