// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'booking_payment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BookingPaymentLink _$BookingPaymentLinkFromJson(Map<String, dynamic> json) =>
    BookingPaymentLink(
      paymentUrl: json['paymentUrl'] as String,
      txnRef: json['txnRef'] as String?,
      expiresAt: json['expiresAt'] as String?,
    );

BookingLastPayment _$BookingLastPaymentFromJson(Map<String, dynamic> json) =>
    BookingLastPayment(
      txnRef: json['txnRef'] as String?,
      result: $enumDecodeNullable(_$BookingPaymentResultEnumMap, json['result'],
              unknownValue: BookingPaymentResult.pending) ??
          BookingPaymentResult.pending,
      responseCode: json['responseCode'] as String?,
    );

const _$BookingPaymentResultEnumMap = {
  BookingPaymentResult.paid: 'paid',
  BookingPaymentResult.failed: 'failed',
  BookingPaymentResult.pending: 'pending',
};

BookingPaymentState _$BookingPaymentStateFromJson(Map<String, dynamic> json) =>
    BookingPaymentState(
      lastPayment: json['lastPayment'] == null
          ? null
          : BookingLastPayment.fromJson(
              json['lastPayment'] as Map<String, dynamic>),
      confirming: json['confirming'] as bool? ?? false,
      holdExpiresAt: json['holdExpiresAt'] as String?,
      serverTime: json['serverTime'] as String?,
    );
