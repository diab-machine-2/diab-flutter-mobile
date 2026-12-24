import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/widget/subscription/phone_validation_helper.dart';

/// Who the visit is for: the signed-in user (PO: name and phone from the
/// app's `userInfo`).
typedef BookingPatientInfo = ({String? name, String? phone});

BookingPatientInfo currentBookingPatient() => (
      name: AppSettings.userInfo?.fullName?.trim(),
      phone: AppSettings.userInfo?.phoneNumber?.trim(),
    );

/// The previous booking flow's rule
/// ([PhoneValidationHelper.validatePhoneAndShowDialog]).
bool isBookingPhoneValid(String? phone) =>
    phone != null &&
    phone.startsWith('+84') &&
    PhoneValidationHelper.isValidPhoneNumber(phone);

/// "0898 502 678" from "+84898502678"; anything unexpected unchanged.
String formatBookingPhone(String phone) {
  final local =
      phone.startsWith('+84') ? '0${phone.substring(3)}' : phone;
  if (!RegExp(r'^\d{10}$').hasMatch(local)) return local;
  return '${local.substring(0, 4)} ${local.substring(4, 7)} '
      '${local.substring(7)}';
}
