import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_branch_sort.dart';

part 'booking_clinic_state.dart';

/// Gives the user's position, or null (refused, off, timed out).
typedef BookingLocator = Future<BookingLatLng?> Function();

/// HF2 / HF2-1: clinics for the chosen need and mode (DM2), with each
/// clinic's branches in "Gần bạn" order once the position is known (DM3).
///
/// Paints the cached list at once and refreshes it (2f only on a cold
/// cache). Offline, after the first list, asks for the position once when
/// [askLocation] is set and some branch has coordinates (HF1b): refusing
/// keeps the server's order and the user picks by hand (2h).
class BookingClinicCubit extends Cubit<BookingClinicState> {
  BookingClinicCubit(
    this._repository, {
    required this.mode,
    this.specialtyId,
    this.askLocation = false,
    BookingLocator? locate,
  })  : _locate = locate ?? BookingLocation.current,
        super(const BookingClinicLoading());

  final BookingRepository _repository;
  final BookingMode? mode;
  final String? specialtyId;
  final bool askLocation;
  final BookingLocator _locate;

  bool _located = false;

  Future<void> load({bool force = false}) async {
    final cached = force
        ? null
        : _repository.peekClinics(specialtyId: specialtyId, mode: mode);
    if (cached != null && cached.isNotEmpty) _show(cached);
    if (!force && state is! BookingClinicLoaded) {
      emit(const BookingClinicLoading());
    }

    final result = await _repository.clinics(
        specialtyId: specialtyId, mode: mode, force: force);
    if (isClosed) return;
    switch (result) {
      case BookingSuccess(:final data):
        if (data.isEmpty) {
          emit(const BookingClinicEmpty());
        } else {
          _show(data);
        }
      case BookingError(:final failure):
        // Keep a list already on screen: the user can still pick from it.
        if (state is! BookingClinicLoaded) emit(BookingClinicError(failure));
    }
    await _locateOnce();
  }

  /// "Thử lại" on the error view (2f timeout, offline).
  Future<void> retry() async {
    emit(const BookingClinicLoading());
    await load(force: true);
  }

  void _show(List<BookingClinic> clinics) {
    final current = state;
    emit(BookingClinicLoaded(
      clinics,
      position: current is BookingClinicLoaded
          ? current.position
          : BookingLocation.last,
    ));
  }

  Future<void> _locateOnce() async {
    final current = state;
    if (_located ||
        !askLocation ||
        mode != BookingMode.offline ||
        current is! BookingClinicLoaded ||
        current.position != null ||
        !current.clinics.any((c) => c.branches.any((b) => b.hasLocation))) {
      return;
    }
    _located = true;
    final position = await _locate();
    if (isClosed || position == null) return;
    final latest = state;
    if (latest is BookingClinicLoaded) {
      emit(BookingClinicLoaded(latest.clinics, position: position));
    }
  }
}

/// "Nội tiết · Đái tháo đường · +15": the first [shown] specialties, then
/// how many more.
String bookingClinicSpecialtyLine(BookingClinic clinic, {int shown = 2}) {
  final names = [
    for (final s in clinic.specialties)
      if ((s.name ?? '').trim().isNotEmpty) s.name!.trim(),
  ];
  if (names.length <= shown) return names.join(' · ');
  return [...names.take(shown), '+${names.length - shown}'].join(' · ');
}

/// "1,2" (vi) / "1.2" (en): one decimal, the locale's separator.
String bookingDistanceNumber(double km, String locale) =>
    NumberFormat('0.0', locale).format(km);

/// Two letters for a clinic without a logo: "Phòng khám Nội tiết Minh Anh"
/// gives "MA" (the last two words, as in the design).
String bookingClinicInitials(String? name) {
  final words = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '';
  final picked = words.length == 1 ? words : words.sublist(words.length - 2);
  return picked
      .map((w) => String.fromCharCode(w.runes.first).toUpperCase())
      .join();
}
