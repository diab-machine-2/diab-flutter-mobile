import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_slot_view.dart';

part 'booking_time_state.dart';

/// HF3: free times of the chosen clinic / branch / doctor over the next
/// 30 days. Paints the cached answer at once (3f only on a cold cache) and
/// refreshes it, since slots fill up (`slotsTtl`).
class BookingTimeCubit extends Cubit<BookingTimeState> {
  BookingTimeCubit(this._repository, this.query, {this.hiddenStartAt})
      : super(const BookingTimeLoading());

  final BookingRepository _repository;

  /// Null when the flow has no clinic yet: nothing can be listed.
  final BookingSlotQuery? query;

  /// A time that can't be picked although it is free ("Đổi lịch": the
  /// appointment's own time).
  final String? hiddenStartAt;

  Future<void> load({bool force = false}) async {
    final q = query;
    if (q == null) {
      emit(const BookingTimeEmpty());
      return;
    }
    final cached = force ? null : _repository.peekSlots(q);
    if (cached != null) _show(cached);

    final result = await _repository.slots(q, force: force);
    if (isClosed) return;
    switch (result) {
      case BookingSuccess(:final data):
        _show(data);
      case BookingError(:final failure):
        if (state is! BookingTimeLoaded) emit(BookingTimeError(failure));
    }
  }

  Future<void> retry() async {
    emit(const BookingTimeLoading());
    await load(force: true);
  }

  void _show(BookingSlotResult fetched) {
    final hidden = hiddenStartAt;
    final result = hidden == null ? fetched : fetched.withoutTime(hidden);
    final days = result.selectableDays;
    emit(days.isEmpty
        ? const BookingTimeEmpty()
        : BookingTimeLoaded(result, days));
  }
}
