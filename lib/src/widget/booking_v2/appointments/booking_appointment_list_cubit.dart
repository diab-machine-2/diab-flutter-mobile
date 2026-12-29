import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

part 'booking_appointment_list_state.dart';

enum BookingAppointmentTab {
  upcoming('upcoming'),
  past('past');

  const BookingAppointmentTab(this.apiValue);

  final String apiValue;
}

/// One tab of "Lịch của tôi" (DS1 / DS2). Paints the last copy at once, then
/// refreshes; follows every change made elsewhere (booked, moved, cancelled)
/// through [BookingRepository.appointmentChanges].
class BookingAppointmentListCubit extends Cubit<BookingAppointmentListState> {
  BookingAppointmentListCubit(this._repository, this.tab)
      : super(const BookingAppointmentListLoading()) {
    _changes = _repository.appointmentChanges.listen(_onChanged);
  }

  final BookingRepository _repository;
  final BookingAppointmentTab tab;
  late final StreamSubscription<BookingAppointment> _changes;

  /// Drops the answer of a page asked before the list was reloaded.
  int _generation = 0;

  /// First page. Every open asks the server ([force]): staff and the hold
  /// timeout change appointments behind the app's back.
  Future<void> load({bool force = true}) async {
    final generation = ++_generation;
    if (state is! BookingAppointmentListLoaded) {
      final cached = _repository.peekAppointments(tab: tab.apiValue);
      if (cached != null) {
        emit(BookingAppointmentListLoaded(cached.items,
            nextCursor: cached.nextCursor));
      }
    }
    final result =
        await _repository.appointments(tab: tab.apiValue, force: force);
    if (isClosed || generation != _generation) return;
    switch (result) {
      case BookingSuccess(:final data):
        emit(BookingAppointmentListLoaded(data.items,
            nextCursor: data.nextCursor));
      case BookingError(:final failure):
        final shown = state;
        emit(shown is BookingAppointmentListLoaded
            ? BookingAppointmentListLoaded(shown.items,
                nextCursor: shown.nextCursor, refreshFailure: failure)
            : BookingAppointmentListError(failure));
    }
  }

  Future<void> retry() {
    if (state is BookingAppointmentListError) {
      emit(const BookingAppointmentListLoading());
    }
    return load();
  }

  Future<void> loadMore() async {
    final shown = state;
    if (shown is! BookingAppointmentListLoaded ||
        shown.nextCursor == null ||
        shown.loadingMore) {
      return;
    }
    final generation = _generation;
    emit(BookingAppointmentListLoaded(shown.items,
        nextCursor: shown.nextCursor, loadingMore: true));
    final result = await _repository.appointments(
        tab: tab.apiValue, cursor: shown.nextCursor);
    final now = state;
    if (isClosed ||
        generation != _generation ||
        now is! BookingAppointmentListLoaded) {
      return;
    }
    switch (result) {
      case BookingSuccess(:final data):
        final known = {for (final a in now.items) a.id};
        emit(BookingAppointmentListLoaded([
          ...now.items,
          for (final a in data.items)
            if (!known.contains(a.id)) a,
        ], nextCursor: data.nextCursor));
      case BookingError():
        emit(BookingAppointmentListLoaded(now.items,
            nextCursor: now.nextCursor, moreFailed: true));
    }
  }

  void _onChanged(BookingAppointment a) {
    final shown = state;
    if (shown is! BookingAppointmentListLoaded) return;
    final index = shown.items.indexWhere((x) => x.id == a.id);
    final items = [...shown.items];
    final belongs = a.status == BookingAppointmentStatus.unknown
        // A status this version doesn't know: stays where the server put it.
        ? index >= 0
        // One whose time is over stays where the server listed it: reading a
        // past visit still marked confirmed must not move it to "Sắp tới".
        : switch (tab) {
            BookingAppointmentTab.upcoming =>
              a.status.isUpcoming && (index >= 0 || !_repository.isOver(a)),
            BookingAppointmentTab.past => !a.status.isUpcoming ||
                (index >= 0 && _repository.isOver(a)),
          };
    if (!belongs) {
      if (index < 0) return;
      items.removeAt(index);
    } else if (index >= 0) {
      items[index] = a;
    } else if (tab == BookingAppointmentTab.past) {
      // The server decides its place.
      load();
      return;
    } else {
      items.add(a);
    }
    if (tab == BookingAppointmentTab.upcoming) {
      items.sort((x, y) => _start(x).compareTo(_start(y)));
    }
    emit(BookingAppointmentListLoaded(
      items,
      nextCursor: shown.nextCursor,
      loadingMore: shown.loadingMore,
      moreFailed: shown.moreFailed,
      refreshFailure: shown.refreshFailure,
    ));
  }

  static DateTime _start(BookingAppointment a) =>
      BookingTime.instant(a.startAt) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  @override
  Future<void> close() {
    _changes.cancel();
    return super.close();
  }
}
