import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_card.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_detail_page.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_list_cubit.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_list_page.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flow_page.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';

import '../../../helpers/localized_app.dart';

/// Serves the mock's appointments [size] at a time.
class _Paged extends BookingMockSource {
  _Paged({super.now}) : super(latency: Duration.zero);

  int size = 20;
  final List<String> asked = [];

  /// Ids listed under "Đã qua" whatever their status, as the server does once
  /// their time is over.
  final Set<String> past = {};

  /// Holds the "Đã qua" answer back until completed.
  Completer<void>? pastAnswers;

  @override
  Future<dynamic> appointments({String? tab, String? cursor}) async {
    asked.add('$tab|$cursor');
    if (tab == 'past') await pastAnswers?.future;
    final all = await super.appointments(tab: tab, cursor: cursor) as Map;
    var items = all['data']['items'] as List;
    if (past.isNotEmpty) {
      final other = await super.appointments(
          tab: tab == 'past' ? 'upcoming' : 'past') as Map;
      items = [...items, ...other['data']['items'] as List]
          .where((a) => past.contains(a['id']) == (tab == 'past'))
          .toList();
    }
    final from = int.parse(cursor ?? '0');
    final to = (from + size).clamp(0, items.length);
    return {
      'meta': {'success': true},
      'data': {
        ...all['data'] as Map<String, dynamic>,
        'items': items.sublist(from, to),
        'nextCursor': to < items.length ? '$to' : null,
      },
    };
  }
}

void main() {
  setUpAll(initTestLocalization);

  late _Paged source;
  late BookingRepository repository;
  late DateTime now;

  setUp(() {
    now = DateTime.now();
    source = _Paged(now: () => now);
    repository =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
  });

  var key = 0;
  Future<BookingAppointment> book({
    int day = 7,
    String time = '13:30',
    bool online = false,
    String? doctorId = 'dr-ha',
  }) async =>
      (await repository.createAppointment(
        CreateBookingAppointmentRequest(
          clinicId: 'cl-weight',
          branchId: online ? null : 'br-q2',
          mode: online ? 'online' : 'offline',
          startAt: '2027-01-${day.toString().padLeft(2, '0')}T$time:00+07:00',
          doctorId: doctorId,
          expectedPrice: 500000,
        ),
        idempotencyKey: 'k${key++}',
      ))
          .dataOrNull!;

  Future<void> cancel(String id) =>
      repository.cancel(id, CancelBookingRequest(reasonCode: 'other'));

  group('cubit', () {
    List<String?> times(BookingAppointmentListCubit c) => [
          for (final a in (c.state as BookingAppointmentListLoaded).items)
            a.startAt!.substring(8, 16)
        ];

    test('loads the next pages once each, without repeats', () async {
      source.size = 2;
      for (var day = 11; day <= 15; day++) {
        await book(day: day);
      }
      final cubit =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.upcoming);
      addTearDown(cubit.close);
      await cubit.load();
      expect(times(cubit), ['11T13:30', '12T13:30']);
      await Future.wait([cubit.loadMore(), cubit.loadMore()]);
      await cubit.loadMore();
      await cubit.loadMore();
      expect(times(cubit),
          ['11T13:30', '12T13:30', '13T13:30', '14T13:30', '15T13:30']);
      expect(source.asked,
          ['upcoming|null', 'upcoming|2', 'upcoming|4']);
    });

    test('a page that fails can be asked again', () async {
      source.size = 1;
      await book(day: 11);
      await book(day: 12);
      final cubit =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.upcoming);
      addTearDown(cubit.close);
      await cubit.load();
      source.failNext(500, 'booking_error');
      await cubit.loadMore();
      expect((cubit.state as BookingAppointmentListLoaded).moreFailed, isTrue);
      expect(times(cubit), hasLength(1));
      await cubit.loadMore();
      expect(times(cubit), hasLength(2));
    });

    test('follows bookings, changes and cancellations without asking again',
        () async {
      await book(day: 12);
      final cubit =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.upcoming);
      addTearDown(cubit.close);
      await cubit.load();
      source.asked.clear();

      final b = await book(day: 11);
      await pumpEventQueue();
      expect(times(cubit), ['11T13:30', '12T13:30']);

      await repository.reschedule(b.id,
          RescheduleBookingRequest(startAt: '2027-01-13T08:00:00+07:00'));
      await pumpEventQueue();
      expect(times(cubit), ['12T13:30', '13T08:00']);

      await cancel(b.id);
      await pumpEventQueue();
      expect(times(cubit), ['12T13:30']);
      expect(source.asked, isEmpty);
    });

    test('ID-49: reading a past visit still confirmed keeps it in "Đã qua"',
        () async {
      final b = await book(day: 7);
      now = DateTime.utc(2027, 1, 9);
      source.past.add(b.id);
      final upcoming =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.upcoming);
      final past =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.past);
      addTearDown(upcoming.close);
      addTearDown(past.close);
      await upcoming.load();
      await past.load();
      expect(times(past), ['07T13:30']);

      await repository.appointment(b.id, force: true);
      await pumpEventQueue();
      expect(times(past), ['07T13:30']);
      expect(times(upcoming), isEmpty);
      expect(
          repository
              .peekAppointments(tab: 'past')
              ?.items
              .map((a) => a.id),
          [b.id]);
      expect(
          repository
              .peekAppointments(tab: 'upcoming')
              ?.items,
          isEmpty);
    });

    test('a failed refresh keeps the list and says so', () async {
      await book();
      final cubit =
          BookingAppointmentListCubit(repository, BookingAppointmentTab.upcoming);
      addTearDown(cubit.close);
      await cubit.load();
      source.failNext(500, 'booking_error');
      await cubit.load();
      final state = cubit.state as BookingAppointmentListLoaded;
      expect(state.items, hasLength(1));
      expect(state.refreshFailure, isNotNull);
    });
  });

  group('kind of the visit booked last', () {
    test('by booking time, not by visit time', () async {
      await book(day: 14, online: true);
      now = now.add(const Duration(minutes: 1));
      await book(day: 7);
      expect(await repository.lastBookedMode(), BookingMode.offline);
      now = now.add(const Duration(minutes: 1));
      await book(day: 8, online: true);
      expect(await repository.lastBookedMode(), BookingMode.online);
    });

    test('nothing booked, or nothing known: offline', () async {
      expect(await repository.lastBookedMode(), BookingMode.offline);
    });

    test('known without asking once both tabs are, until one is outdated',
        () async {
      final a = await book(day: 7);
      now = now.add(const Duration(minutes: 1));
      final b = await book(day: 14, online: true);
      expect(repository.peekLastBookedMode(), isNull);
      await repository.lastBookedMode();
      source.asked.clear();
      // At any age: only a change here outdates it.
      now = now.add(const Duration(minutes: 10));
      expect(repository.peekLastBookedMode(), BookingMode.online);
      expect(source.asked, isEmpty);

      // The cancelled one is in neither cached page now.
      await cancel(b.id);
      expect(repository.peekLastBookedMode(), isNull);
      expect(await repository.lastBookedMode(), BookingMode.online);
      expect(repository.peekLastBookedMode(), BookingMode.online);
      expect(a.mode, BookingMode.offline);
    });

    test('a slow server does not hold the button', () async {
      await book(online: true);
      await repository.appointments();
      source.pastAnswers = Completer<void>();
      expect(
          await repository.lastBookedMode(
              wait: const Duration(milliseconds: 20)),
          BookingMode.online);
      source.pastAnswers!.complete();
    });
  });

  group('page', () {
    BookingMode openedMode(WidgetTester tester) => tester
        .widget<BookingV2FlowPage>(find.byType(BookingV2FlowPage))
        .mode;

    Future<void> pump(WidgetTester tester) async {
      await pumpLocalized(tester,
          home: BookingAppointmentListPage(repository: repository));
      await tester.pumpAndSettle();
    }

    testWidgets('DS1: cards, soonest first; DS2 on its tab', (tester) async {
      await tester.runAsync(() async {
        await book(day: 14, doctorId: null);
        await book(day: 7);
        await cancel((await book(day: 8)).id);
      });
      await pump(tester);
      expect(find.byType(BookingAppointmentCard), findsNWidgets(2));
      expect(find.text('Thứ Năm, 07/01/2027'), findsOneWidget);
      expect(find.textContaining('BS. Nguyễn Thu Hà · Nội tiết'),
          findsOneWidget);
      expect(find.text('Để DiaB chọn'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Thứ Năm, 07/01/2027')).dy,
          lessThan(tester.getTopLeft(find.text('Thứ Năm, 14/01/2027')).dy));

      await tester.tap(find.text('Đã qua'));
      await tester.pumpAndSettle();
      expect(find.byType(BookingAppointmentCard), findsOneWidget);
      expect(find.text('Đã huỷ'), findsOneWidget);
      expect(find.text('Đặt lịch mới'), findsOneWidget);
    });

    testWidgets('waiting for payment counts down, then asks the server',
        (tester) async {
      await tester.runAsync(() => book(online: true));
      await tester.pumpWidget(const SizedBox());
      await pumpLocalized(tester,
          home: BookingAppointmentListPage(repository: repository));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Khám online · Zoom'), findsOneWidget);
      expect(find.textContaining('Giữ chỗ còn '), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('DS3: nothing yet, the button opens the clinic flow',
        (tester) async {
      await pump(tester);
      expect(find.text('Chưa có lịch hẹn'), findsOneWidget);
      await tester.tap(find.widgetWithText(BookingButton, 'Đặt lịch khám'));
      await tester.pumpAndSettle();
      expect(openedMode(tester), BookingMode.offline);
    });

    testWidgets('"Đặt lịch mới" opens the flow of the visit booked last',
        (tester) async {
      await tester.runAsync(() async {
        await book(day: 7);
        now = now.add(const Duration(minutes: 1));
        // Booked later, for a later day, and in the other tab.
        await cancel((await book(day: 14, online: true)).id);
      });
      await pump(tester);
      await tester.tap(find.widgetWithText(BookingButton, 'Đặt lịch mới'));
      await tester.pumpAndSettle();
      expect(openedMode(tester), BookingMode.online);
    });

    testWidgets('"Đặt lịch mới" opens at once when the last visit is known',
        (tester) async {
      await tester.runAsync(() => book(day: 7, online: true));
      await pump(tester);
      now = now.add(const Duration(minutes: 10));
      // Any request from now on would hang.
      source.pastAnswers = Completer<void>();
      await tester.tap(find.widgetWithText(BookingButton, 'Đặt lịch mới'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(BookingV2FlowPage), findsOneWidget);
      expect(openedMode(tester), BookingMode.online);
      source.pastAnswers!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('error with nothing to show: retry', (tester) async {
      await tester.runAsync(() async {
        await repository.bootstrap();
        await book();
      });
      source.failNext(500, 'booking_error');
      await pump(tester);
      expect(find.byType(BookingAppointmentCard), findsNothing);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.byType(BookingAppointmentCard), findsOneWidget);
    });

    testWidgets('a card opens its detail', (tester) async {
      await tester.runAsync(book);
      await pump(tester);
      await tester.tap(find.byType(BookingAppointmentCard));
      await tester.pumpAndSettle();
      expect(find.byType(BookingAppointmentDetailPage), findsOneWidget);
      expect(find.textContaining('Mã lịch DK-'), findsOneWidget);
    });
  });
}
