import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

part 'booking_appointment_detail_state.dart';

/// HF9. Paints the copy the list already has, and always asks the server
/// again: what can still be done (`canCancel`, `actionLocked`...) and the
/// photo links only hold for a while.
class BookingAppointmentDetailCubit
    extends Cubit<BookingAppointmentDetailState> {
  BookingAppointmentDetailCubit(this._repository, this.id)
      : super(const BookingAppointmentDetailLoading());

  final BookingRepository _repository;
  final String id;

  Future<void> load() async {
    if (state is! BookingAppointmentDetailLoaded) {
      final cached = _repository.peekAppointment(id);
      if (cached != null) emit(BookingAppointmentDetailLoaded(cached));
    }
    final result = await _repository.appointment(id);
    if (isClosed) return;
    switch (result) {
      case BookingSuccess(:final data):
        emit(BookingAppointmentDetailLoaded(data));
      case BookingError(:final failure):
        final shown = state;
        final gone = failure.code == BookingFailure.otherPhone ||
            failure.code == BookingFailure.notFound;
        emit(shown is BookingAppointmentDetailLoaded && !gone
            ? BookingAppointmentDetailLoaded(shown.appointment,
                refreshFailure: failure)
            : BookingAppointmentDetailError(failure));
    }
  }

  Future<void> retry() {
    emit(const BookingAppointmentDetailLoading());
    return load();
  }

  /// The answer of a change or a cancellation: no need to ask again.
  void show(BookingAppointment appointment) =>
      emit(BookingAppointmentDetailLoaded(appointment));
}
