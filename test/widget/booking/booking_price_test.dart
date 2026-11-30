import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/create_dsmes_booking_request.dart';
import 'package:medical/src/widget/booking_clinic/helper/booking_price.dart';
import 'package:medical/src/widget/booking_clinic/pages/booking_clinic_select_service.dart';
import 'package:medical/src/widget/dsmes_appointment/model/dsmes_clinic_model.dart';

/// `api/clinics/profile` data shaped like production on 30/11/2026.
DsmesClinicModel _clinic({Map<String, dynamic>? sale}) =>
    DsmesClinicModel.fromJson({
      'id': 816,
      'service_list': {
        'categories': [
          {
            'type': 'telemedicine',
            'data': [
              {'id': 233156, 'from_price': 350000, 'to_price': 350000},
              {'id': 233174, 'from_price': 700000, 'to_price': 700000},
              {'id': 233173, 'from_price': 0, 'to_price': 0},
              {
                'id': 233190,
                'price_type': 'free',
                'from_price': 100000,
                'to_price': 100000
              },
            ],
          },
        ],
      },
      if (sale != null) 'sale_service_list': sale,
    });

Map<String, dynamic> _sale(List<Map<String, dynamic>> services) =>
    {'id': 1, 'services': services};

void main() {
  group('BookingPrice.total — regular services (utility)', () {
    test('sums from_price of the selected services', () {
      final info = PaymentInfo(services: [
        ServiceItem(id: 233156, quantity: 1),
        ServiceItem(id: 233174, quantity: 1),
      ]);
      expect(BookingPrice.total(paymentInfo: info, clinic: _clinic()),
          1050000);
    });

    test('free services (0đ or price_type free) cost 0', () {
      final info = PaymentInfo(services: [
        ServiceItem(id: 233173, quantity: 1),
        ServiceItem(id: 233190, quantity: 1),
      ]);
      expect(BookingPrice.total(paymentInfo: info, clinic: _clinic()), 0);
    });

    test('ignores sale_service_list when no sale_services were sent', () {
      final clinic = _clinic(sale: _sale([
        {'service_item_id': 233156, 'price': 350000, 'price_discount': 0},
      ]));
      final info =
          PaymentInfo(services: [ServiceItem(id: 233156, quantity: 1)]);
      expect(BookingPrice.total(paymentInfo: info, clinic: clinic), 350000,
          reason: 'utility never gets the benefit voucher price');
    });

    test('no payment info or unknown service → 0', () {
      expect(BookingPrice.total(paymentInfo: null, clinic: _clinic()), 0);
      expect(
          BookingPrice.total(
              paymentInfo:
                  PaymentInfo(services: [ServiceItem(id: 1, quantity: 1)]),
              clinic: _clinic()),
          0);
    });
  });

  group('BookingPrice.total — voucher sale_services (benefit)', () {
    test('100% voucher → 0 (book without VNPay)', () {
      final clinic = _clinic(sale: _sale([
        {'service_item_id': 233156, 'price': 350000, 'price_discount': 0},
      ]));
      final info = PaymentInfo(
          services: [], saleServices: [ServiceItem(id: 233156, quantity: 1)]);
      expect(BookingPrice.total(paymentInfo: info, clinic: clinic), 0);
    });

    test('partial voucher → price_discount, not 0 and not from_price', () {
      final clinic = _clinic(sale: _sale([
        {'service_item_id': 233174, 'price': 700000, 'price_discount': 210000},
      ]));
      final info = PaymentInfo(
          services: [], saleServices: [ServiceItem(id: 233174, quantity: 1)]);
      expect(BookingPrice.total(paymentInfo: info, clinic: clinic), 210000);
    });

    test('item missing from the sale list costs its regular price', () {
      final clinic = _clinic(sale: _sale([
        {'service_item_id': 233174, 'price': 700000, 'price_discount': 0},
      ]));
      final info = PaymentInfo(services: [], saleServices: [
        ServiceItem(id: 233174, quantity: 1),
        ServiceItem(id: 233156, quantity: 1),
      ]);
      expect(BookingPrice.total(paymentInfo: info, clinic: clinic), 350000);
    });
  });

  group('isSelectableServiceCategory', () {
    test('telemedicine booking lists only telemedicine categories', () {
      expect(
          isSelectableServiceCategory(
              categoryType: 'telemedicine',
              serviceType: 'telemedicine',
              isExamination: false),
          isTrue);
      expect(
          isSelectableServiceCategory(
              categoryType: 'at_clinic',
              serviceType: 'telemedicine',
              isExamination: false),
          isFalse,
          reason: 'an at-clinic programme must not be paid as telemedicine');
    });

    test('examination flow keeps telemedicine and at-clinic categories', () {
      for (final type in ['telemedicine', 'at_clinic']) {
        expect(
            isSelectableServiceCategory(
                categoryType: type,
                serviceType: 'telemedicine',
                isExamination: true),
            isTrue);
      }
      expect(
          isSelectableServiceCategory(
              categoryType: 'at_home',
              serviceType: 'telemedicine',
              isExamination: true),
          isFalse);
    });
  });
}
