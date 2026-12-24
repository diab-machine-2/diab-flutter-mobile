import 'package:easy_localization/easy_localization.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

/// Half-day groups on HF3 (Sáng / Chiều / Tối), by the clinic's clock. Same
/// cut-offs as the server's `nextSessions[].period` (before 12h, 12h–17h,
/// after), so a session picked on HF2c opens on the group it named.
enum BookingDayPeriod { morning, afternoon, evening }

/// How HF3 shows the slots response (Figma 3b, 3c, 3d):
/// - a slot whose Zoom rooms are all taken (`zoom_full`) is not listed;
/// - a full or past slot is listed greyed out and cannot be picked;
/// - a half-day with nothing to pick is hidden entirely;
/// - a day with nothing to pick is left off the date strip;
/// - tapping a day picks its earliest free slot.
///
/// Designer to confirm: the 3c title says full/past slots are hidden, its
/// note says greyed out. Greyed out is used here (the time is still
/// readable, so the user sees the clinic's hours); `zoom_full` is hidden as
/// both online notes ask.
extension BookingSlotView on BookingSlot {
  /// Listed at all: everything except `zoom_full`.
  bool get isListed => unavailableReason != 'zoom_full';

  /// Can be picked.
  bool get isSelectable => available;

  BookingDayPeriod? get period {
    final start = BookingTime.wall(startAt);
    if (start == null) return null;
    if (start.hour < 12) return BookingDayPeriod.morning;
    if (start.hour < 17) return BookingDayPeriod.afternoon;
    return BookingDayPeriod.evening;
  }
}

extension BookingSlotDayView on BookingSlotDay {
  bool get hasSelectable => slots.any((s) => s.isSelectable);

  /// What 3b picks when the day is tapped; null on a day with none.
  BookingSlot? get earliestSelectable {
    BookingSlot? best;
    DateTime? bestAt;
    for (final s in slots) {
      if (!s.isSelectable) continue;
      final at = BookingTime.instant(s.startAt);
      if (best == null ||
          (at != null && bestAt != null && at.isBefore(bestAt))) {
        best = s;
        bestAt = at;
      }
    }
    return best;
  }

  /// Listed slots grouped by half-day, in time order, without the groups
  /// that have nothing to pick (3c: "Buổi hết giờ thì ẩn cả nhóm").
  Map<BookingDayPeriod, List<BookingSlot>> get slotsByPeriod {
    final groups = <BookingDayPeriod, List<BookingSlot>>{};
    for (final s in slots) {
      final p = s.period;
      if (p == null || !s.isListed) continue;
      groups.putIfAbsent(p, () => []).add(s);
    }
    for (final list in groups.values) {
      list.sort((a, b) => a.startAt.compareTo(b.startAt));
    }
    return {
      for (final p in BookingDayPeriod.values)
        if (groups[p]?.any((s) => s.isSelectable) ?? false) p: groups[p]!,
    };
  }
}

extension BookingSlotResultView on BookingSlotResult {
  /// The date strip: days with at least one slot to pick (3d), in order.
  /// Empty = "Không còn giờ trống trong 30 ngày".
  List<BookingSlotDay> get selectableDays =>
      days.where((d) => d.hasSelectable).toList(growable: false);

  /// The same answer with the time [startAt] greyed out.
  BookingSlotResult withoutTime(String startAt) {
    final at = BookingTime.instant(startAt);
    return BookingSlotResult(
      clinicId: clinicId,
      mode: mode,
      doctorId: doctorId,
      price: price,
      durationMinutes: durationMinutes,
      days: [
        for (final d in days)
          BookingSlotDay(
            date: d.date,
            hasAvailable: d.hasAvailable,
            slots: [
              for (final s in d.slots)
                BookingTime.instant(s.startAt) == at
                    ? BookingSlot(
                        startAt: s.startAt,
                        endAt: s.endAt,
                        branchId: s.branchId,
                      )
                    : s,
            ],
          ),
      ],
    );
  }

  /// The day a slot belongs to, to restore the selection when coming back.
  BookingSlotDay? dayOf(BookingSlot slot) {
    for (final d in days) {
      if (d.slots.any((s) => s.startAt == slot.startAt)) return d;
    }
    return null;
  }
}

/// Where HF3 should land when it opens: a session picked on HF2c (its day
/// and half-day). Null = "Xem ngày khác", "Để DiaB chọn" or no doctor step.
class BookingSlotHint {
  const BookingSlotHint({required this.date, this.period});

  /// `yyyy-MM-dd`, as `nextSessions[].date`.
  final String date;
  final BookingDayPeriod? period;

  static BookingSlotHint? fromSession(BookingDoctorSession session) {
    final date = session.date;
    if (date == null) return null;
    return BookingSlotHint(
      date: date,
      period: switch (session.period) {
        'morning' => BookingDayPeriod.morning,
        'afternoon' => BookingDayPeriod.afternoon,
        'evening' => BookingDayPeriod.evening,
        _ => null,
      },
    );
  }
}

/// The slot HF3 selects by itself (PO, 2026-12-21), in this order:
/// 1. [current] (back from a later step) while it can still be picked;
/// 2. the earliest free slot of [hint]'s half-day on [hint]'s day, else of
///    that day;
/// 3. the earliest free slot overall.
/// Null when nothing can be picked (3d).
BookingSlot? bookingInitialSlot(
  BookingSlotResult result, {
  BookingSlot? current,
  BookingSlotHint? hint,
}) {
  final days = result.selectableDays;
  if (days.isEmpty) return null;
  if (current != null) {
    for (final d in days) {
      for (final s in d.slots) {
        if (s.startAt == current.startAt && s.isSelectable) return s;
      }
    }
  }
  if (hint != null) {
    final day = days.where((d) => d.date == hint.date).firstOrNull;
    if (day != null) {
      final inPeriod = hint.period == null
          ? null
          : day.slotsByPeriod[hint.period]
              ?.where((s) => s.isSelectable)
              .firstOrNull;
      return inPeriod ?? day.earliestSelectable;
    }
  }
  return days.first.earliestSelectable;
}

/// "Sáng" / "Chiều" / "Tối".
String bookingPeriodLabel(BookingDayPeriod period) => switch (period) {
      BookingDayPeriod.morning => R.string.the_morning2.tr(),
      BookingDayPeriod.afternoon => R.string.the_afternoon2.tr(),
      BookingDayPeriod.evening => R.string.evening_first_upper_case.tr(),
    };
