import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

part 'booking_need_state.dart';

/// HF1 "Nhu cầu khám": the needs (specialties) the server has enabled for
/// [_mode]. Paints the cached copy at once, then refreshes.
class BookingNeedCubit extends Cubit<BookingNeedState> {
  BookingNeedCubit(this._repository, this._mode)
      : super(const BookingNeedInitial());

  final BookingRepository _repository;
  final BookingMode? _mode;

  /// Guards against an older answer landing after a newer one.
  int _request = 0;

  Future<void> load() => _refresh(force: false);

  /// "Thử lại", or a manual refresh: always asks the server.
  Future<void> retry() => _refresh(force: true);

  Future<void> _refresh({required bool force}) async {
    final request = ++_request;
    if (state is! BookingNeedLoaded) {
      final cached = _repository.peekSpecialties(mode: _mode) ??
          _repository.cachedBootstrap?.specialties;
      emit(cached != null && cached.isNotEmpty
          ? _split(cached)
          : const BookingNeedLoading());
    }

    final result = await _repository.specialties(mode: _mode, force: force);
    if (isClosed || request != _request) return;
    switch (result) {
      case BookingSuccess(:final data):
        emit(data.isEmpty ? const BookingNeedEmpty() : _split(data));
      case BookingError(:final failure):
        // Something on screen is better than an error page.
        if (state is! BookingNeedLoaded) emit(BookingNeedError(failure));
    }
  }

  /// PO (2026-12-21): no "Khám tổng quát / Cần tư vấn" card in either flow,
  /// so needs of kind `general` / `unsure` are not shown.
  static BookingNeedState _split(List<BookingSpecialty> all) {
    final grid = all.where((s) => s.kind != 'general' && s.kind != 'unsure');
    return grid.isEmpty
        ? const BookingNeedEmpty()
        : BookingNeedLoaded(grid: List.unmodifiable(grid));
  }
}
