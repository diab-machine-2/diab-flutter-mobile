import 'package:json_annotation/json_annotation.dart';

part 'booking_requests.g.dart';

/// `POST App/BookingApp/appointments`. The `Idempotency-Key` header is not
/// part of the body: see `BookingRepository.createAppointment`.
@JsonSerializable(createFactory: false, includeIfNull: false)
class CreateBookingAppointmentRequest {
  CreateBookingAppointmentRequest({
    required this.clinicId,
    required this.mode,
    required this.startAt,
    this.branchId,
    this.doctorId,
    this.specialtyId,
    this.note,
    this.photoUrls,
    this.expectedPrice,
    this.useBenefit,
    this.fullName,
    this.phone,
  });

  final String clinicId;

  /// `online` | `offline`.
  final String mode;

  /// The slot's `startAt`, unchanged.
  final String startAt;

  /// Required for offline.
  final String? branchId;

  /// null = "Để DiaB chọn".
  final String? doctorId;
  final String? specialtyId;
  final String? note;
  final List<String>? photoUrls;

  /// Price the user saw; a mismatch returns `booking_price_changed`.
  final int? expectedPrice;

  /// true = take one use of the bundle; left out to pay as usual. Fails with
  /// `booking_benefit_unavailable` when the bundle no longer covers it.
  final bool? useBenefit;

  /// The app profile's name, used when the booking profile has none.
  final String? fullName;

  /// Only when the account has no valid phone and the user typed one for
  /// this booking (PO: as in the old flow).
  // TODO(BE): the API doc of 22/12 has no phone field yet; ask to accept it.
  final String? phone;

  Map<String, dynamic> toJson() => _$CreateBookingAppointmentRequestToJson(this);
}

@JsonSerializable(createFactory: false, includeIfNull: false)
class RescheduleBookingRequest {
  RescheduleBookingRequest({required this.startAt, this.branchId});

  final String startAt;
  final String? branchId;

  Map<String, dynamic> toJson() => _$RescheduleBookingRequestToJson(this);
}

@JsonSerializable(createFactory: false, includeIfNull: false)
class CancelBookingRequest {
  CancelBookingRequest({this.reasonCode, this.reason});

  /// A code from `bootstrap.config.cancelReasons`; an unknown one is a 400.
  final String? reasonCode;

  /// Free note, at most 250 characters.
  final String? reason;

  Map<String, dynamic> toJson() => _$CancelBookingRequestToJson(this);
}
