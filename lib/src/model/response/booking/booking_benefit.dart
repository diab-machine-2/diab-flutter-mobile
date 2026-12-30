import 'package:json_annotation/json_annotation.dart';

part 'booking_benefit.g.dart';

/// `GET benefit`: whether the user's bundle pays for a visit. Read only: a
/// use is only taken when the visit is booked with `useBenefit`.
@JsonSerializable(createToJson: false)
class BookingBenefitQuote {
  BookingBenefitQuote({
    this.covered = false,
    this.reason,
    this.benefit,
    this.payableAmount = 0,
  });

  final bool covered;

  /// Why not, when not [covered]: `no_bundle` | `not_included` |
  /// `exhausted` | `free_visit`.
  final String? reason;

  /// Set when [covered].
  final BookingBenefit? benefit;

  /// What the user pays when the benefit is used.
  final int payableAmount;

  static const notIncluded = 'not_included';
  static const exhausted = 'exhausted';

  factory BookingBenefitQuote.fromJson(Map<String, dynamic> json) =>
      _$BookingBenefitQuoteFromJson(json);
}

/// A bundle item that pays for a visit. An appointment only names it.
@JsonSerializable(createToJson: false)
class BookingBenefit {
  BookingBenefit({
    this.id,
    this.name,
    this.isUnlimited = false,
    this.remaining,
    this.remainingAfter,
  });

  final String? id;
  final String? name;

  /// The counts are null then.
  final bool isUnlimited;
  final int? remaining;

  /// Left once this visit is booked.
  final int? remainingAfter;

  factory BookingBenefit.fromJson(Map<String, dynamic> json) =>
      _$BookingBenefitFromJson(json);
}
