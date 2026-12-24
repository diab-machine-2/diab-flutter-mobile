import 'package:easy_localization/easy_localization.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

/// What the list and the detail read from an appointment.
extension BookingAppointmentView on BookingAppointment {
  bool get isOnline => mode == BookingMode.online;

  /// "Trung tâm…" for a clinic without branches.
  String get placeName => branch?.name ?? clinic?.name ?? '';

  /// The branch in the shape the shared map row takes.
  BookingBranch? get mapBranch {
    final b = branch;
    if (b == null) return null;
    return BookingBranch(
      id: b.id,
      name: b.name,
      address: b.address,
      latitude: b.latitude,
      longitude: b.longitude,
    );
  }

  /// The doctor in the shape the shared avatar takes.
  BookingDoctor? get cardDoctor {
    final d = doctor;
    if (d == null) return null;
    return BookingDoctor(
        id: d.id, displayName: d.displayName, avatarUrl: d.avatarUrl);
  }

  /// "BS. Nguyễn Thu Hà · Nội tiết", or that DiaB picks one.
  String get doctorLine {
    final d = doctor;
    if (d == null) return R.string.booking_doctor_let_diab.tr();
    return [d.displayName, d.specialtiesText]
        .where((s) => s != null && s.trim().isNotEmpty)
        .join(' · ');
  }

  int? get minutes {
    final start = BookingTime.instant(startAt);
    final end = BookingTime.instant(endAt);
    if (start == null || end == null || !end.isAfter(start)) return null;
    return end.difference(start).inMinutes;
  }
}
