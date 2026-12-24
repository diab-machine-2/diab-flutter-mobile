part of 'booking_order_list_cubit.dart';

sealed class BookingOrderListState {
  const BookingOrderListState();
}

class BookingOrderListLoading extends BookingOrderListState {
  const BookingOrderListLoading();
}

class BookingOrderListLoaded extends BookingOrderListState {
  const BookingOrderListLoaded(this.items);

  /// Newest first; may be empty.
  final List<MedicationOrderItem> items;

  /// The API gives orders no status, so age decides (user, 2026-12-23): more
  /// than [_recent] after the request, an order moves to "Đã qua".
  // TODO(BE): use the order's own status once `App/MedicationRequest` has one.
  static const _recent = Duration(days: 30);

  List<MedicationOrderItem> itemsFor(BookingAppointmentTab tab, DateTime now) =>
      [
        for (final order in items)
          if (_isPast(order, now) == (tab == BookingAppointmentTab.past)) order,
      ];

  static bool _isPast(MedicationOrderItem order, DateTime now) {
    final at = order.createDate;
    return at != null && now.difference(at) > _recent;
  }
}

class BookingOrderListError extends BookingOrderListState {
  const BookingOrderListError();
}
