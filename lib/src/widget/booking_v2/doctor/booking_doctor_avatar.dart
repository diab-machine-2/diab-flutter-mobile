import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';

import '../clinic/booking_clinic_cubit.dart';

/// Doctor photo, or the last two initials of the name on a tinted square
/// (HF2c "MK"). Decorative: the name is always written next to it.
class BookingDoctorAvatar extends StatelessWidget {
  const BookingDoctorAvatar({super.key, required this.doctor, this.size = 56});

  final BookingDoctor doctor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = doctor.avatarUrl;
    final fallback = Container(
      alignment: Alignment.center,
      color: R.color.color0xffECFFFD,
      child: Text(
        bookingClinicInitials(doctor.fullName ?? doctor.nameForDisplay),
        style: R.style.boldLargeStyle.copyWith(color: R.color.main_1),
        maxLines: 1,
        textScaler: TextScaler.noScaling,
      ),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.square(
          dimension: size,
          child: url == null || url.isEmpty
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => fallback,
                  errorWidget: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}

/// "Nội tiết · Đái tháo đường": the doctor's specialties, in server order.
String bookingDoctorSpecialtyLine(BookingDoctor doctor) => [
      for (final s in doctor.specialties)
        if ((s.name ?? '').trim().isNotEmpty) s.name!.trim(),
    ].join(' · ');
