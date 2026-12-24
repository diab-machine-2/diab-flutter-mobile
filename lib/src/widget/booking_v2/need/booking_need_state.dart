part of 'booking_need_cubit.dart';

sealed class BookingNeedState {
  const BookingNeedState();
}

class BookingNeedInitial extends BookingNeedState {
  const BookingNeedInitial();
}

/// Nothing cached yet: skeleton grid.
class BookingNeedLoading extends BookingNeedState {
  const BookingNeedLoading();
}

/// [grid]: the needs to show (kind `normal` or none), in server order.
class BookingNeedLoaded extends BookingNeedState {
  const BookingNeedLoaded({required this.grid});

  final List<BookingSpecialty> grid;
}

/// The server answered with no enabled need.
class BookingNeedEmpty extends BookingNeedState {
  const BookingNeedEmpty();
}

/// Failed with nothing on screen (an error with a list keeps the list).
class BookingNeedError extends BookingNeedState {
  const BookingNeedError(this.failure);

  final BookingFailure failure;
}
