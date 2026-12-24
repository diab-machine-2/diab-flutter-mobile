import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/subscription/phone_validation_helper.dart';

void main() {
  group('isValidPhoneNumber', () {
    test('accepts VN mobile numbers in local and +84 form', () {
      expect(PhoneValidationHelper.isValidPhoneNumber('0378281603'), isTrue);
      expect(PhoneValidationHelper.isValidPhoneNumber('+84378281603'), isTrue);
    });

    test('rejects a Zalo ID stored as the profile phone', () {
      // Zalo-registered accounts get their Zalo ID in phoneNumber.
      expect(
          PhoneValidationHelper.isValidPhoneNumber('5192314455119'), isFalse);
      expect(PhoneValidationHelper.isValidPhoneNumber(''), isFalse);
    });
  });

  group('ensureValidBookingPhone', () {
    testWidgets('returns a valid phone without asking', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ));

      final phone = await PhoneValidationHelper.ensureValidBookingPhone(
          ctx, '+84378281603');

      expect(phone, '+84378281603');
      expect(find.byType(BottomSheet), findsNothing);
    });
  });
}
