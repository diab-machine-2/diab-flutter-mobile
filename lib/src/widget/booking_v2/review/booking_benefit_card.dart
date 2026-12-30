import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_benefit.dart';

import '../flow/booking_flow_cubit.dart';

/// Under the doctor and price on HF5: the bundle benefit that pays for this
/// visit, or why none does. Nothing for a user without a bundle.
class BookingBenefitCard extends StatelessWidget {
  const BookingBenefitCard(
      {super.key, required this.flow, required this.locked});

  final BookingFlowState flow;

  /// Being booked or paid: the choice is made.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookingFlowCubit>();
    final quote = flow.benefit;
    if (flow.benefitPending) {
      return _box(title: R.string.booking_benefit_checking.tr());
    }
    if (flow.benefitFailed) {
      return _box(
        title: R.string.booking_benefit_failed.tr(),
        action: R.string.retry.tr(),
        onAction: cubit.loadBenefit,
      );
    }
    if (quote == null) return const SizedBox.shrink();
    if (!quote.covered) {
      final why = switch (quote.reason) {
        BookingBenefitQuote.exhausted =>
          R.string.booking_benefit_exhausted.tr(),
        BookingBenefitQuote.notIncluded =>
          R.string.booking_benefit_not_included.tr(),
        _ => null,
      };
      return why == null ? const SizedBox.shrink() : _box(title: why);
    }
    final benefit = quote.benefit;
    final unlimited = benefit?.isUnlimited ?? false;
    final uses = flow.usesBenefit;
    final left = uses ? benefit?.remainingAfter : benefit?.remaining;
    return _box(
      title: !uses
          ? R.string.booking_benefit_available.tr()
          : unlimited
              ? R.string.booking_benefit_use_unlimited.tr()
              : R.string.booking_benefit_use.tr(),
      lines: [
        if (benefit?.name case final name?) name,
        if (unlimited)
          R.string.booking_benefit_unlimited.tr()
        else if (left != null)
          uses
              ? R.string.booking_benefit_left_after.tr(args: ['$left'])
              : R.string.booking_benefit_left.tr(args: ['$left']),
      ],
      highlighted: uses,
      action: uses
          ? R.string.booking_benefit_decline.tr()
          : R.string.booking_benefit_accept.tr(),
      onAction: () => cubit.declineBenefit(uses),
    );
  }

  Widget _box({
    required String title,
    List<String> lines = const [],
    bool highlighted = false,
    String? action,
    VoidCallback? onAction,
  }) {
    final hasDetails = lines.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: EdgeInsets.fromLTRB(14, 12, 14, action == null ? 12 : 4),
      decoration: BoxDecoration(
        color: highlighted
            ? R.color.bookingStatusSuccessBg
            : R.color.bookingStatusNeutralBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.card_giftcard,
                size: 20,
                color: highlighted
                    ? R.color.bookingStatusSuccessText
                    : R.color.accentColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: hasDetails
                          ? R.style.boldNormalStyle
                          : R.style.normalTextStyle,
                    ),
                    for (final line in lines) ...[
                      const SizedBox(height: 2),
                      Text(line, style: R.style.smallTextStyle.neutral3),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (action != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: locked ? null : onAction,
                child: Text(
                  action,
                  style: R.style.boldNormalStyle
                      .copyWith(color: R.color.accentColor),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
