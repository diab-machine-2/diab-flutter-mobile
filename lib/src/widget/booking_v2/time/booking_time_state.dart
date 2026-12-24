part of 'booking_time_cubit.dart';

sealed class BookingTimeState {
  const BookingTimeState();
}

/// 3f: nothing cached yet.
class BookingTimeLoading extends BookingTimeState {
  const BookingTimeLoading();
}

class BookingTimeLoaded extends BookingTimeState {
  const BookingTimeLoaded(this.result, this.days);

  final BookingSlotResult result;

  /// The date strip: only days with something to pick (3d).
  final List<BookingSlotDay> days;
}

/// 3d: nothing free in the next 30 days.
class BookingTimeEmpty extends BookingTimeState {
  const BookingTimeEmpty();
}

class BookingTimeError extends BookingTimeState {
  const BookingTimeError(this.failure);

  final BookingFailure failure;
}
