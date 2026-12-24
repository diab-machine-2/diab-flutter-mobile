import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/medication_order_response.dart';

import '../common/booking_card.dart';

/// A medicine or lab test order among the appointments. It has a request
/// date but no visit time, and the API gives it no status: always
/// "Đã yêu cầu".
class BookingOrderCard extends StatelessWidget {
  const BookingOrderCard({super.key, required this.order, required this.onTap});

  final MedicationOrderItem order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final medicine = order.isMedicine;
    final name =
        ((medicine ? order.prescriptionName : order.diagnose) ?? '').trim();
    final date = order.createDate;
    return BookingCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: SvgPicture.asset(
                  medicine
                      ? R.icons.ic_purchase_medicine
                      : R.icons.ic_paraclinical,
                  width: 24,
                  height: 24,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  medicine
                      ? R.string.benefit_medicine.tr()
                      : R.string.benefit_lab_testing.tr(),
                  style: R.style.boldLargeStyle
                      .copyWith(color: R.color.accentColor),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: R.color.bookingStatusSuccessBg,
                  borderRadius: BorderRadius.circular(12.5),
                ),
                child: Text(
                  R.string.benefit_already_requested.tr(),
                  style: R.style.boldSmallStyle
                      .copyWith(color: R.color.bookingStatusSuccessText),
                ),
              ),
            ],
          ),
          if (name.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              name,
              style: R.style.boldNormalStyle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (date != null) ...[
            const SizedBox(height: 4),
            Text(
              R.string.booking_order_requested_on
                  .tr(args: [DateFormat('dd/MM/yyyy').format(date)]),
              style: R.style.normalTextStyle.neutral3,
            ),
          ],
        ],
      ),
    );
  }
}
