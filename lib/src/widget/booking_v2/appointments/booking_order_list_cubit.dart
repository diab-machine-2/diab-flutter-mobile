import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/medication_order_response.dart';

import 'booking_appointment_list_cubit.dart';

part 'booking_order_list_state.dart';

/// Medicine and lab test orders of the bundle, listed with the appointments
/// when "Lịch hẹn" is opened from "Quyền lợi".
class BookingOrderListCubit extends Cubit<BookingOrderListState> {
  BookingOrderListCubit(this._repository)
      : super(const BookingOrderListLoading());

  final AppRepository _repository;

  /// Orders already on screen stay when a refresh fails.
  Future<void> load() async {
    if (state is BookingOrderListError) emit(const BookingOrderListLoading());
    final result = await _repository.getMedicationOrders();
    if (isClosed) return;
    result.when(
      success: (data) => emit(BookingOrderListLoaded([...?data.items]..sort(
          (a, b) => (b.createDatetime ?? 0).compareTo(a.createDatetime ?? 0)))),
      failure: (_) {
        if (state is! BookingOrderListLoaded) {
          emit(const BookingOrderListError());
        }
      },
    );
  }
}
