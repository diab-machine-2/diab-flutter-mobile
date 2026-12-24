part of 'booking_appointment_list_cubit.dart';

sealed class BookingAppointmentListState {
  const BookingAppointmentListState();
}

class BookingAppointmentListLoading extends BookingAppointmentListState {
  const BookingAppointmentListLoading();
}

/// [items] may be empty (DS3).
class BookingAppointmentListLoaded extends BookingAppointmentListState {
  const BookingAppointmentListLoaded(
    this.items, {
    this.nextCursor,
    this.loadingMore = false,
    this.moreFailed = false,
    this.refreshFailure,
  });

  final List<BookingAppointment> items;

  /// Null on the last page.
  final String? nextCursor;
  final bool loadingMore;

  /// The next page did not load: the list ends with a retry.
  final bool moreFailed;

  /// The list shown is an older copy: the last refresh failed.
  final BookingFailure? refreshFailure;
}

/// Nothing to show at all.
class BookingAppointmentListError extends BookingAppointmentListState {
  const BookingAppointmentListError(this.failure);

  final BookingFailure failure;
}
