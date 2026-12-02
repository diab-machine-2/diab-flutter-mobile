import 'package:medical/src/model/request/create_dsmes_booking_request.dart';
import 'package:medical/src/widget/dsmes_appointment/model/dsmes_clinic_model.dart';

/// Amount the patient pays in-app for a telemedicine booking, from the
/// clinic's `api/clinics/profile` data.
///
/// - Voucher (benefit) booking — [PaymentInfo.saleServices] is set: each item
///   costs its `price_discount` from `sale_service_list` (0 when the voucher
///   covers 100%). An item missing from the sale list costs its regular price.
/// - Regular (utility) booking — only [PaymentInfo.services]: each item costs
///   its `from_price` from `service_list`, 0 when the service is free.
///
/// Unknown service ids count as 0, as before.
class BookingPrice {
  BookingPrice._();

  static int total({
    required PaymentInfo? paymentInfo,
    required DsmesClinicModel? clinic,
  }) {
    if (paymentInfo == null) return 0;
    final saleItems = paymentInfo.saleServices;
    final items = saleItems ?? paymentInfo.services;
    var total = 0;
    for (final item in items) {
      if (saleItems != null) {
        final sale = clinic?.saleServiceList?.findByServiceId(item.id);
        if (sale != null) {
          total += sale.priceDiscount;
          continue;
        }
      }
      final service = findService(clinic, item.id);
      if (service != null && !isFree(service)) total += service.fromPrice;
    }
    return total;
  }

  static ServiceData? findService(DsmesClinicModel? clinic, int id) {
    for (final category in clinic?.serviceList.categories ?? const []) {
      for (final service in category.data) {
        if (service.id == id) return service;
      }
    }
    return null;
  }

  /// `price_type == 'free'` or both prices zero.
  static bool isFree(ServiceData service) =>
      service.priceType == 'free' ||
      (service.fromPrice == 0 && service.toPrice == 0);
}
