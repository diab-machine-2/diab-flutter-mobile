import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/my_benefit_response.dart';

void main() {
  test('ID-58: the need of the new booking system, or none', () {
    expect(MyBenefitItem.fromJson({'bookingSpecialtyId': 'sp-1'})
        .bookingSpecialtyId, 'sp-1');
    expect(MyBenefitItem.fromJson(<String, dynamic>{}).bookingSpecialtyId,
        isNull);
  });
}
