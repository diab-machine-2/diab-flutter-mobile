import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/time/booking_slot_view.dart';

BookingSlot _slot(String hhmm, {bool available = true, String? reason}) =>
    BookingSlot(
      startAt: '2026-12-17T$hhmm:00+07:00',
      available: available,
      unavailableReason: reason,
    );

void main() {
  test('3c: zoom_full is not listed, full/past are listed but not pickable',
      () {
    final day = BookingSlotDay(date: '2026-12-17', slots: [
      _slot('08:00', available: false, reason: 'past'),
      _slot('08:40', available: false, reason: 'zoom_full'),
      _slot('09:20'),
    ]);
    final morning = day.slotsByPeriod[BookingDayPeriod.morning]!;
    expect(morning.map((s) => s.startAt.substring(11, 16)), ['08:00', '09:20']);
    expect(morning.first.isSelectable, isFalse);
  });

  test('3c: a half-day with nothing to pick is hidden', () {
    final day = BookingSlotDay(date: '2026-12-17', slots: [
      _slot('08:00', available: false, reason: 'full'),
      _slot('13:30'),
    ]);
    expect(day.slotsByPeriod.keys, [BookingDayPeriod.afternoon]);
  });

  test('3b: tapping a day picks its earliest free slot', () {
    final day = BookingSlotDay(date: '2026-12-17', slots: [
      _slot('13:30'),
      _slot('08:00', available: false, reason: 'past'),
      _slot('09:20'),
    ]);
    expect(day.earliestSelectable?.startAt, '2026-12-17T09:20:00+07:00');
  });

  test('3d: days without a free slot are left off the strip', () {
    final result = BookingSlotResult(days: [
      BookingSlotDay(date: '2026-12-17', slots: [_slot('08:00')]),
      BookingSlotDay(date: '2026-12-18', slots: [
        _slot('08:00', available: false, reason: 'full'),
      ]),
      BookingSlotDay(date: '2026-12-20'),
    ]);
    expect(result.selectableDays.map((d) => d.date), ['2026-12-17']);
  });

  test('evening slots group separately (clinic clock, not device zone)', () {
    expect(_slot('18:00').period, BookingDayPeriod.evening);
    expect(_slot('11:59').period, BookingDayPeriod.morning);
    // An offset no test machine here uses: device-local time would differ.
    expect(
      BookingSlot(startAt: '2026-12-17T08:00:00-09:00', available: true).period,
      BookingDayPeriod.morning,
    );
  });

  test('half-day cut-offs match the server\'s nextSessions periods', () {
    expect(_slot('12:00').period, BookingDayPeriod.afternoon);
    expect(_slot('16:59').period, BookingDayPeriod.afternoon);
    expect(_slot('17:00').period, BookingDayPeriod.evening);
  });

  group('bookingInitialSlot (PO 2026-12-21: a time is always selected)', () {
    BookingSlot at(String date, String hhmm,
            {bool available = true, String? reason}) =>
        BookingSlot(
          startAt: '${date}T$hhmm:00+07:00',
          available: available,
          unavailableReason: reason,
        );

    final result = BookingSlotResult(days: [
      BookingSlotDay(date: '2026-12-16', slots: [
        at('2026-12-16', '08:00', available: false, reason: 'past'),
        at('2026-12-16', '13:30'),
      ]),
      BookingSlotDay(date: '2026-12-17', slots: [
        at('2026-12-17', '08:30'),
        at('2026-12-17', '09:00'),
        at('2026-12-17', '14:00', available: false, reason: 'full'),
        at('2026-12-17', '15:00'),
      ]),
    ]);

    test('"Xem ngày khác": the earliest free time overall', () {
      expect(bookingInitialSlot(result)?.startAt,
          '2026-12-16T13:30:00+07:00');
    });

    test('a session from HF2c: the earliest of that half-day', () {
      final pick = bookingInitialSlot(result,
          hint: const BookingSlotHint(
              date: '2026-12-17', period: BookingDayPeriod.afternoon));
      expect(pick?.startAt, '2026-12-17T15:00:00+07:00',
          reason: '14:00 is full');
    });

    test('a session whose half-day filled up: the earliest of that day', () {
      final pick = bookingInitialSlot(result,
          hint: const BookingSlotHint(
              date: '2026-12-17', period: BookingDayPeriod.evening));
      expect(pick?.startAt, '2026-12-17T08:30:00+07:00');
    });

    test('a session on a day now full: the earliest overall', () {
      final pick = bookingInitialSlot(result,
          hint: const BookingSlotHint(
              date: '2026-12-20', period: BookingDayPeriod.morning));
      expect(pick?.startAt, '2026-12-16T13:30:00+07:00');
    });

    test('back from a later step: the time already picked stays', () {
      final pick = bookingInitialSlot(result,
          current: at('2026-12-17', '09:00'),
          hint: const BookingSlotHint(date: '2026-12-16'));
      expect(pick?.startAt, '2026-12-17T09:00:00+07:00');
    });

    test('the time picked before is now taken: the rules start over', () {
      final pick = bookingInitialSlot(result,
          current: at('2026-12-17', '14:00'));
      expect(pick?.startAt, '2026-12-16T13:30:00+07:00');
    });

    test('nothing free (3d): null', () {
      expect(bookingInitialSlot(BookingSlotResult(days: [])), isNull);
    });

    test('a server session maps to its half-day', () {
      final hint = BookingSlotHint.fromSession(
          BookingDoctorSession(date: '2026-12-17', period: 'afternoon'));
      expect(hint?.date, '2026-12-17');
      expect(hint?.period, BookingDayPeriod.afternoon);
      expect(BookingSlotHint.fromSession(BookingDoctorSession()), isNull);
    });
  });
}
