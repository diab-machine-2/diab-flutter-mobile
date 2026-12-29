import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';

import '../clinic/booking_branch_map.dart';
import '../clinic/booking_clinic_cubit.dart';
import 'booking_icons.dart';

/// HF5 / HF9 line: icon on the left; label, title and lines on the right.
class BookingInfoRow extends StatelessWidget {
  const BookingInfoRow({
    super.key,
    required this.leading,
    required this.title,
    this.label,
    this.titleColor,
    this.lines = const [],
    this.strongLine,
    this.below,
  });

  final Widget leading;
  final String? label;
  final String title;
  final Color? titleColor;
  final List<String> lines;
  final String? strongLine;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    return Row(
      // One line only (online clinic): level with its logo.
      crossAxisAlignment: label == null && below == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        leading,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null)
                Text(
                  label!.toUpperCase(),
                  style: R.style.semiBoldSmallStyle.neutral3
                      .copyWith(fontSize: 11, letterSpacing: 0.6),
                ),
              if (label != null) const SizedBox(height: 2),
              Text(
                title,
                style: R.style.boldLargeStyle
                    .copyWith(color: titleColor, height: 1.3),
              ),
              for (final line in lines)
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(line, style: R.style.smallTextStyle.neutral3),
                ],
              if (strongLine != null) ...[
                const SizedBox(height: 2),
                Text(strongLine!, style: R.style.boldNormalStyle),
              ],
              if (below != null) ...[const SizedBox(height: 10), below!],
            ],
          ),
        ),
      ],
    );
  }
}

class BookingRoundIcon extends StatelessWidget {
  const BookingRoundIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 20,
        backgroundColor: R.color.backgroundColorNew,
        child: Icon(icon, size: 20, color: R.color.accentColor),
      );
}

/// "ĐỊA ĐIỂM": the branch, its address and the way there ([showMap]).
class BookingPlaceRow extends StatelessWidget {
  const BookingPlaceRow({
    super.key,
    required this.label,
    required this.clinicName,
    required this.branch,
    this.showMap = true,
  });

  final String label;
  final String? clinicName;

  /// Null for a clinic without branches (2j).
  final BookingBranch? branch;
  final bool showMap;

  @override
  Widget build(BuildContext context) {
    final branch = this.branch;
    final map = showMap && branch != null && branch.hasLocation;
    return BookingInfoRow(
      leading: const BookingRoundIcon(Icons.location_on_outlined),
      label: label,
      title: branch?.name ?? clinicName ?? '',
      titleColor: R.color.accentColor,
      // The compact map block writes the address itself.
      lines: [if (!map || kBookingStaticMapEnabled) branch?.address ?? ''],
      below: map ? BookingBranchMap(branch: branch) : null,
    );
  }
}

/// An online clinic's logo, or its initials, with the camera badge.
class BookingOnlineClinicLogo extends StatelessWidget {
  const BookingOnlineClinicLogo({super.key, required this.name, this.logoUrl});

  final String? name;
  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl ?? '';
    final fallback = ColoredBox(
      color: R.color.accentColor,
      child: Center(
        child: Text(
          bookingClinicInitials(name),
          textScaler: TextScaler.noScaling,
          style: R.style.boldNormalStyle.copyWith(color: R.color.white),
        ),
      ),
    );
    return ExcludeSemantics(
      child: BookingOnlineBadge(
        logo: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox.square(
            dimension: 40,
            child: url.isEmpty
                ? fallback
                : CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => fallback,
                    errorWidget: (_, __, ___) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}
