import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/repo/booking/booking_time.dart';
import 'package:medical/src/widget/booking_v2/common/booking_date_format.dart';
import 'package:medical/src/widget/booking_v2/common/booking_date_tile.dart';

import '../../../helpers/localized_app.dart';

void main() {
  final thursday = BookingTime.wall('2026-07-16T13:30:00+07:00')!;

  // First in the file: no MaterialApp has loaded intl's date symbols yet.
  group('formats', () {
    test('weekday, capitalised as in the design', () {
      expect(bookingWeekday(thursday, 'vi'), 'Thứ Năm');
      expect(bookingWeekday(DateTime(2026, 7, 19), 'vi'), 'Chủ Nhật');
      expect(bookingWeekday(thursday, 'en'), 'Thursday');
    });

    test('weekday takes a region, and falls back to English', () {
      expect(bookingWeekday(thursday, 'vi_VN'), 'Thứ Năm');
      expect(bookingWeekday(thursday, 'xx'), 'Thursday');
    });

    test('month and full date', () {
      expect(bookingMonthYear(thursday), '07/2026');
      expect(bookingFullDate(thursday, 'vi'), 'Thứ Năm, 16/07/2026');
      expect(
          bookingFullDate(DateTime(2026, 7, 2), 'en'), 'Thursday, 02/07/2026');
    });

    test('time range', () {
      const start = '2026-07-16T13:30:00+07:00';
      expect(bookingTimeRange(start, '2026-07-16T14:00:00+07:00'),
          '13:30 – 14:00');
      expect(bookingTimeRange(start, null), '13:30');
      expect(bookingTimeRange(start, 'soon'), '13:30');
      expect(bookingTimeRange(null, start), '');
    });
  });

  group('tile', () {
    setUpAll(initTestLocalization);

    Future<void> pumpTile(
      WidgetTester tester,
      DateTime date, {
      Locale locale = const Locale('vi'),
      double textScale = 1,
    }) =>
        pumpLocalized(
          tester,
          locale: locale,
          home: Scaffold(
            body: Center(
              child: MediaQuery.withClampedTextScaling(
                minScaleFactor: textScale,
                child: BookingDateTile(date: date),
              ),
            ),
          ),
        );

    testWidgets('month, day and weekday in Vietnamese', (tester) async {
      await pumpTile(tester, thursday);
      expect(find.text('07/2026'), findsOneWidget);
      expect(find.text('16'), findsOneWidget);
      expect(find.text('Thứ Năm'), findsOneWidget);
      expect(find.bySemanticsLabel('Thứ Năm, 16/07/2026'), findsOneWidget);
      expect(tester.getSize(find.byType(BookingDateTile)).width, 72);
      expect(
          tester.getSize(find.byType(BookingDateTile)).height, closeTo(96, 3));
    });

    testWidgets('weekday in English', (tester) async {
      await pumpTile(tester, thursday, locale: const Locale('en'));
      expect(find.text('Thursday'), findsOneWidget);
    });

    testWidgets('keeps its width with long text at 1.5x on a small screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpTile(tester, DateTime(2026, 12, 30),
          locale: const Locale('en'), textScale: 1.5);
      expect(tester.takeException(), isNull);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(tester.getSize(find.byType(BookingDateTile)).width, 72);
    });
  });
}
