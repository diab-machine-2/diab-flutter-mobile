import 'package:json_annotation/json_annotation.dart';

part 'booking_payment.g.dart';

/// `POST appointments/{id}/payment-url`: one signed VNPAY attempt. Every
/// call makes a new [txnRef]; the app opens [paymentUrl] unchanged.
@JsonSerializable(createToJson: false)
class BookingPaymentLink {
  BookingPaymentLink({required this.paymentUrl, this.txnRef, this.expiresAt});

  final String paymentUrl;

  /// Matches [BookingLastPayment.txnRef] of the same attempt.
  final String? txnRef;

  /// 15 minutes, or the end of the hold when that comes first.
  final String? expiresAt;

  factory BookingPaymentLink.fromJson(Map<String, dynamic> json) =>
      _$BookingPaymentLinkFromJson(json);
}

/// Decided by the server from VNPAY's own notification, never by the app.
enum BookingPaymentResult {
  @JsonValue('paid')
  paid,
  @JsonValue('failed')
  failed,
  @JsonValue('pending')
  pending,
}

@JsonSerializable(createToJson: false)
class BookingLastPayment {
  BookingLastPayment({
    this.txnRef,
    this.result = BookingPaymentResult.pending,
    this.responseCode,
  });

  final String? txnRef;

  /// A value this app does not know counts as "not settled yet".
  @JsonKey(unknownEnumValue: BookingPaymentResult.pending)
  final BookingPaymentResult result;

  /// `vnp_ResponseCode`; null while pending.
  final String? responseCode;

  factory BookingLastPayment.fromJson(Map<String, dynamic> json) =>
      _$BookingLastPaymentFromJson(json);
}

/// `GET appointments/{id}/payment`. The numeric `status` / `paymentStatus`
/// it also carries are internal: screens read `appointments/{id}` instead.
@JsonSerializable(createToJson: false)
class BookingPaymentState {
  BookingPaymentState({
    this.lastPayment,
    this.confirming = false,
    this.holdExpiresAt,
    this.serverTime,
  });

  /// null until a payment link was requested.
  final BookingLastPayment? lastPayment;
  final bool confirming;
  final String? holdExpiresAt;
  final String? serverTime;

  factory BookingPaymentState.fromJson(Map<String, dynamic> json) =>
      _$BookingPaymentStateFromJson(json);
}
