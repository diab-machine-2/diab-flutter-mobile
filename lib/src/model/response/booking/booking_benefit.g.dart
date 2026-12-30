// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'booking_benefit.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BookingBenefitQuote _$BookingBenefitQuoteFromJson(Map<String, dynamic> json) =>
    BookingBenefitQuote(
      covered: json['covered'] as bool? ?? false,
      reason: json['reason'] as String?,
      benefit: json['benefit'] == null
          ? null
          : BookingBenefit.fromJson(json['benefit'] as Map<String, dynamic>),
      payableAmount: (json['payableAmount'] as num?)?.toInt() ?? 0,
    );

BookingBenefit _$BookingBenefitFromJson(Map<String, dynamic> json) =>
    BookingBenefit(
      id: json['id'] as String?,
      name: json['name'] as String?,
      isUnlimited: json['isUnlimited'] as bool? ?? false,
      remaining: (json['remaining'] as num?)?.toInt(),
      remainingAfter: (json['remainingAfter'] as num?)?.toInt(),
    );
