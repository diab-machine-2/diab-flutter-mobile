import 'dart:async';

import 'package:add_2_calendar_new/add_2_calendar_new.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_detail_page.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_device_calendar.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_join_room.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_reschedule_page.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flow_page.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_gateway.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_page.dart';

import '../../../helpers/localized_app.dart';

class _Source extends BookingMockSource {
  _Source() : super(latency: Duration.zero);

  final List<CancelBookingRequest> cancelled = [];
  final List<RescheduleBookingRequest> moved = [];

  /// The hold is over, but the server has not cancelled the booking yet.
  bool lateRelease = false;

  @override
  Future<dynamic> appointment(String id) async {
    final answer = await super.appointment(id) as Map<String, dynamic>;
    if (!lateRelease) return answer;
    return {
      ...answer,
      'data': {
        ...answer['data'] as Map<String, dynamic>,
        'holdExpiresAt': '2026-01-01T08:00:00+07:00',
      },
    };
  }

  @override
  Future<dynamic> cancel(String id, CancelBookingRequest body) {
    cancelled.add(body);
    return super.cancel(id, body);
  }

  @override
  Future<dynamic> reschedule(String id, RescheduleBookingRequest body) {
    moved.add(body);
    return super.reschedule(id, body);
  }
}

class _Gateway implements BookingPaymentGateway {
  int opened = 0;
  final Completer<BookingGatewayReturn> closed = Completer();

  @override
  Future<BookingGatewayReturn> open(String paymentUrl) {
    opened++;
    return closed.future;
  }
}

void main() {
  setUpAll(initTestLocalization);

  late _Source source;
  late BookingRepository repository;
  late BookingAppointment booked;

  /// Books, applies [patch] on the server, and opens HF9.
  Future<void> open(
    WidgetTester tester, {
    bool online = false,
    bool lateRelease = false,
    String? doctorId = 'dr-ha',
    Map<String, dynamic> patch = const {},
    String? id,
  }) async {
    source = _Source()..lateRelease = lateRelease;
    repository =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
    // A week ahead at 13:30, never a Sunday (closed in the mock).
    var day = DateTime.now().add(const Duration(days: 7));
    if (day.weekday == DateTime.sunday) day = day.add(const Duration(days: 1));
    String two(int v) => v.toString().padLeft(2, '0');
    await tester.runAsync(() async {
      await repository.bootstrap();
      booked = (await repository.createAppointment(
        CreateBookingAppointmentRequest(
          clinicId: 'cl-weight',
          branchId: online ? null : 'br-q2',
          mode: online ? 'online' : 'offline',
          startAt: '${day.year}-${two(day.month)}-${two(day.day)}'
              'T13:30:00+07:00',
          doctorId: doctorId,
          expectedPrice: 500000,
          note: 'Đau gối',
        ),
        idempotencyKey: 'k',
      ))
          .dataOrNull!;
      if (patch.isNotEmpty) source.patchAppointment(booked.id, patch);
    });
    await pumpLocalized(
      tester,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
              bookingAppointmentRoute(id ?? booked.id, repository: repository)),
          child: const Text('host'),
        ),
      ),
    );
    await tester.tap(find.text('host'));
    // Not settle: a countdown never does.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder button(String label) => find.widgetWithText(BookingButton, label);

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<BookingButton>(button(label)).onPressed != null;

  testWidgets('9: a confirmed visit at the clinic', (tester) async {
    // Tall enough to build the rows below the map.
    tester.view.physicalSize =
        const Size(800, 1200) * tester.view.devicePixelRatio;
    addTearDown(tester.view.reset);
    await open(tester);
    for (final text in [
      '13:30 – 14:00',
      'Đã xác nhận',
      'Mã lịch ${booked.code}',
      'BS. Nguyễn Thu Hà',
      '500.000đ · 30 phút',
      'Đau gối',
      'Thêm vào lịch',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(button('Huỷ lịch'), findsOneWidget);
    expect(button('Đổi lịch'), findsOneWidget);
    expect(find.text('Vào phòng khám'), findsNothing);
  });

  testWidgets('ID-58: a visit the bundle paid for', (tester) async {
    await open(tester, patch: {
      'price': 0,
      'benefit': {'id': 'b1', 'name': 'Khám cơ xương khớp'},
    });
    expect(find.text('Miễn phí · 30 phút'), findsOneWidget);
    expect(find.text('Quyền lợi: Khám cơ xương khớp'), findsOneWidget);
  });

  testWidgets('ID-52: opening a cancelled visit shows no "Đã huỷ lịch hẹn"',
      (tester) async {
    await open(tester, patch: {
      'status': 'CANCELLED',
      'statusLabel': 'Đã huỷ',
      'canCancel': false,
      'canReschedule': false,
    });
    expect(find.text('Đã huỷ'), findsOneWidget);
    expect(find.text('Đã huỷ lịch hẹn'), findsNothing);
  });

  testWidgets('ID-47, ID-50: online, the camera check and how to get help',
      (tester) async {
    await open(tester, online: true, patch: {
      'status': 'CONFIRMED',
      'statusLabel': 'Đã xác nhận',
      'holdExpiresAt': null,
    });
    expect(find.text('Kiểm tra camera & mic'), findsOneWidget);
    await tester.tap(find.text('Hỗ trợ'));
    await tester.pumpAndSettle();
    expect(find.text('Không tham gia được? Liên hệ để được đổi lịch.'),
        findsOneWidget);
  });

  testWidgets('online: the room button is there, still off', (tester) async {
    await open(tester, online: true, patch: {
      'status': 'CONFIRMED',
      'statusLabel': 'Đã xác nhận',
      'holdExpiresAt': null,
      'canReschedule': true,
    });
    expect(enabled(tester, 'Vào phòng khám'), isFalse);
    expect(find.text('ĐỊA ĐIỂM'), findsNothing);
  });

  group('online room', () {
    const room = {
      'status': 'opened',
      'canJoin': true,
      'joinUrl': 'https://zoom.us/j/81234567890?pwd=aBc.1',
      'meetingId': '812 3456 7890',
      'password': '123456',
    };
    const waiting = {
      'status': 'waiting_doctor',
      'canJoin': false,
      'joinUrl': null,
      'meetingId': null,
      'password': null,
    };
    const confirmed = {
      'status': 'CONFIRMED',
      'statusLabel': 'Đã xác nhận',
      'holdExpiresAt': null,
    };
    late List<(String, String)> joined;
    late Completer<void> joining;
    VoidCallback? refuse;

    setUp(() {
      final original = openBookingRoom;
      addTearDown(() => openBookingRoom = original);
      joined = [];
      joining = Completer();
      openBookingRoom = (id, password, {onJoinFailed}) {
        joined.add((id, password));
        refuse = onJoinFailed;
        return joining.future;
      };
    });

    testWidgets('open: joins with the Zoom SDK, once', (tester) async {
      await open(tester, online: true, patch: {...confirmed, 'video': room});
      expect(enabled(tester, 'Vào phòng khám'), isTrue);
      expect(find.textContaining('Nút sáng lên'), findsNothing);
      await tester.tap(button('Vào phòng khám'));
      await tester.pump();
      await tester.tap(find.byType(BookingJoinRoom));
      await tester.pump();
      expect(joined, [('81234567890', '123456')]);
      joining.complete();
      await tester.pump();
      expect(enabled(tester, 'Vào phòng khám'), isTrue);
    });

    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('says so when Zoom does not let the user in', (tester) async {
      // Made in the test's own fake time, so it can end the spinner.
      joining = Completer();
      await open(tester, online: true, patch: {...confirmed, 'video': room});
      await tester.tap(button('Vào phòng khám'));
      joining.complete();
      await frames(tester);
      expect(find.text('Chưa vào được phòng khám'), findsNothing);
      // Zoom answers seconds after the join call returned.
      refuse!();
      await frames(tester);
      expect(find.text('Chưa vào được phòng khám'), findsOneWidget);
      await tester.tap(button('Đã hiểu'));
      await frames(tester);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(enabled(tester, 'Vào phòng khám'), isTrue);
    });

    testWidgets('a refusal after the page is gone is ignored', (tester) async {
      await open(tester, online: true, patch: {...confirmed, 'video': room});
      await tester.tap(button('Vào phòng khám'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      refuse!();
      joining.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('off while the server says so, or without a meeting',
        (tester) async {
      for (final video in [
        waiting,
        {...room, 'canJoin': false},
        {'canJoin': true},
      ]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, online: true, patch: {...confirmed, 'video': video});
        expect(enabled(tester, 'Vào phòng khám'), isFalse);
        expect(find.textContaining('Nút sáng lên'), findsOneWidget);
      }
    });

    testWidgets('"Đang khám" can go back in', (tester) async {
      await open(tester,
          online: true,
          patch: {...confirmed, 'status': 'IN_PROGRESS', 'video': room});
      expect(enabled(tester, 'Vào phòng khám'), isTrue);
    });

    testWidgets('lights up by itself near the visit', (tester) async {
      String at(Duration d) => DateTime.now().toUtc().add(d).toIso8601String();
      await open(tester, online: true, patch: {
        ...confirmed,
        'startAt': at(const Duration(minutes: 10)),
        'endAt': at(const Duration(minutes: 40)),
        'video': waiting,
      });
      expect(enabled(tester, 'Vào phòng khám'), isFalse);
      source.patchAppointment(booked.id, {'video': room});
      await tester.pump(bookingRoomPollInterval);
      await tester.pump(const Duration(milliseconds: 100));
      expect(enabled(tester, 'Vào phòng khám'), isTrue);
    });

    testWidgets('a visit days away is not asked about', (tester) async {
      await open(tester, online: true, patch: confirmed);
      source.patchAppointment(booked.id, {'video': room});
      await tester.pump(bookingRoomPollInterval * 2);
      await tester.pump(const Duration(milliseconds: 100));
      expect(enabled(tester, 'Vào phòng khám'), isFalse);
    });

    test('the meeting can come from the link alone', () {
      BookingVideo link(String? url) =>
          BookingVideo(canJoin: true, joinUrl: url);
      final v = link('https://us05web.zoom.us/j/81234567890?pwd=aBc.1');
      expect((v.meetingNumber, v.passcode, v.isOpen),
          ('81234567890', 'aBc.1', true));
      expect(link('https://zoom.us/my/someone').isOpen, isFalse);
      expect(link(null).isOpen, isFalse);
      expect(link('https://zoom.us/j/81234567890').passcode, '');
    });
  });

  testWidgets('9d, 9e, 9f: what each state says and offers', (tester) async {
    for (final (status, label, notice, action) in [
      ('IN_PROGRESS', 'Đang khám', 'Bạn đang trong lượt khám', null),
      ('COMPLETED', 'Đã khám', 'Lượt khám đã hoàn tất', 'Đặt lịch mới'),
      (
        'NO_SHOW',
        'Đã bỏ lỡ',
        'Bạn chưa đến khám theo lịch này',
        'Đặt lịch mới'
      ),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, patch: {
        'status': status,
        'statusLabel': label,
        'canCancel': false,
        'canReschedule': false,
      });
      expect(find.text(notice), findsOneWidget, reason: status);
      expect(find.text(label), findsOneWidget, reason: status);
      expect(find.text('Thêm vào lịch'), findsNothing, reason: status);
      expect(find.byType(BookingButton),
          action == null ? findsNothing : findsOneWidget,
          reason: status);
      if (action != null) expect(button(action), findsOneWidget);
    }
  });

  testWidgets('actionLocked: only "Liên hệ"', (tester) async {
    await open(tester, patch: {
      'canCancel': false,
      'canReschedule': false,
      'actionLocked': true,
    });
    expect(button('Đổi lịch'), findsNothing);
    expect(button('Huỷ lịch'), findsNothing);
    await tester.tap(button('Liên hệ'));
    await tester.pumpAndSettle();
    expect(find.text('Cần hỗ trợ?'), findsOneWidget);
  });

  testWidgets('RS5: needs a reason, sends it, then RS6', (tester) async {
    await open(tester);
    await tester.tap(button('Huỷ lịch'));
    await tester.pumpAndSettle();
    expect(find.text('Huỷ lịch hẹn?'), findsOneWidget);
    bool ready() =>
        tester.widgetList<BookingButton>(button('Huỷ lịch')).last.onPressed !=
        null;
    expect(ready(), isFalse);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(ready(), isFalse);
    await tester.enterText(find.byType(TextField), 'Bận họp');
    await tester.pump();
    expect(ready(), isTrue);
    await tester.tap(find.text('Đặt nhầm giờ hoặc bác sĩ'));
    await tester.pump();

    source.failNext(500, 'booking_error');
    await tester.tap(button('Huỷ lịch').last);
    await tester.pumpAndSettle();
    // Still open, nothing lost.
    expect(find.text('Bận họp'), findsOneWidget);
    await tester.tap(button('Huỷ lịch').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));

    expect(source.cancelled.last.reasonCode, 'wrong_booking');
    expect(source.cancelled.last.reason, 'Bận họp');
    expect(find.text('Huỷ lịch hẹn?'), findsNothing);
    expect(find.text('Đã huỷ'), findsOneWidget);
    // Said once, right after cancelling.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Đã huỷ lịch hẹn'), findsNothing);
    expect(find.text('Thêm vào lịch'), findsNothing);
    await tester.tap(button('Đặt lịch mới'));
    await tester.pumpAndSettle();
    final flow =
        tester.widget<BookingV2FlowPage>(find.byType(BookingV2FlowPage));
    expect(flow.mode, booked.mode);
    expect(flow.clinicId, isNull);
    // The toast's own timer.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('"Giữ lịch" changes nothing', (tester) async {
    await open(tester);
    await tester.tap(button('Huỷ lịch'));
    await tester.pumpAndSettle();
    await tester.tap(button('Giữ lịch'));
    await tester.pumpAndSettle();
    expect(source.cancelled, isEmpty);
    expect(button('Đổi lịch'), findsOneWidget);
  });

  testWidgets('cancelled too late: says so and shows "Liên hệ"',
      (tester) async {
    await open(tester);
    await tester.tap(button('Huỷ lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lý do khác'));
    await tester.pump();
    source.patchAppointment(booked.id, {
      'canCancel': false,
      'canReschedule': false,
      'actionLocked': true,
    });
    await tester.tap(button('Huỷ lịch').last);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Đã quá thời hạn'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(button('Liên hệ'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('RS2/RS3: another time, same doctor and branch', (tester) async {
    await open(tester);
    await tester.tap(button('Đổi lịch'));
    await tester.pumpAndSettle();
    expect(find.text('LỊCH HIỆN TẠI'), findsOneWidget);
    expect(find.textContaining('13:30 · '), findsOneWidget);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(find.textContaining('Đổi sang '), findsOneWidget);

    await tester.tap(find.textContaining('Đổi sang '));
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    final sent = source.moved.single;
    expect(sent.branchId, 'br-q2');
    expect(sent.startAt, isNot(booked.startAt));
    expect(find.byType(BookingReschedulePage), findsNothing);
    final hour = sent.startAt.substring(11, 16);
    expect(find.textContaining('$hour – '), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('9c: the time was taken meanwhile, pick another', (tester) async {
    await open(tester);
    await tester.tap(button('Đổi lịch'));
    await tester.pumpAndSettle();
    source.failNext(409, 'booking_slot_taken');
    await tester.tap(find.textContaining('Đổi sang '));
    await tester.pumpAndSettle();
    expect(find.text('Giờ khám vừa hết chỗ'), findsOneWidget);
    await tester.tap(find.text('Chọn giờ khác'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingReschedulePage), findsOneWidget);
    expect(find.textContaining('Đổi sang '), findsOneWidget);
  });

  testWidgets('booked elsewhere at the new time: stays, to pick another',
      (tester) async {
    await open(tester);
    await tester.tap(button('Đổi lịch'));
    await tester.pumpAndSettle();
    source.failNext(409, 'booking_customer_overlap');
    await tester.tap(find.textContaining('Đổi sang '));
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã có lịch vào giờ này'), findsOneWidget);
    await tester.tap(find.text('Chọn giờ khác'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingReschedulePage), findsOneWidget);
    expect(find.textContaining('Đổi sang '), findsOneWidget);
  });

  testWidgets('waiting for payment: countdown, pay or cancel', (tester) async {
    await open(tester, online: true);
    expect(find.textContaining('Giữ chỗ còn '), findsOneWidget);
    expect(button('Huỷ lịch'), findsOneWidget);
    expect(find.text('Thêm vào lịch'), findsNothing);
    final original = bookingPaymentGateway;
    addTearDown(() => bookingPaymentGateway = original);
    final gateway = _Gateway();
    bookingPaymentGateway = () => gateway;
    await tester.tap(button('Thanh toán'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // ID-03: VNPAY is over the appointment, with no screen in between.
    expect(gateway.opened, 1);
    expect(find.byType(BookingPaymentPage), findsNothing);
    expect(tester.widget<BookingButton>(button('Thanh toán')).loading, isTrue);
    expect(tester.widget<BookingButton>(button('Huỷ lịch')).onPressed, isNull);
    gateway.closed.complete(BookingGatewayReturn.cancelled);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final page =
        tester.widget<BookingPaymentPage>(find.byType(BookingPaymentPage));
    expect(page.standalone, isTrue);
    expect(page.payment.appointment.id, booked.id);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('hold over, server still "waiting": nothing left to pay',
      (tester) async {
    await open(tester, online: true, lateRelease: true);
    expect(find.text('Chờ thanh toán'), findsOneWidget);
    expect(find.text('Hết giờ giữ chỗ'), findsOneWidget);
    expect(button('Thanh toán'), findsNothing);
    expect(button('Đặt lịch mới'), findsOneWidget);
  });

  testWidgets('an appointment of another phone number', (tester) async {
    await open(tester, id: 'someone-else');
    expect(find.text('Thử lại'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    source.failNext(403, 'booking_other_phone');
    await pumpLocalized(tester,
        home: BookingAppointmentDetailPage(
            id: 'someone-else', repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập sai số điện thoại'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
  });

  testWidgets('RS1: the calendar event', (tester) async {
    Event? added;
    final original = bookingCalendarOpener;
    bookingCalendarOpener = (event) async {
      added = event;
      return true;
    };
    addTearDown(() => bookingCalendarOpener = original);
    await open(tester);
    await tester.tap(find.text('Thêm vào lịch'));
    await tester.pump();
    expect(added!.startDate.toUtc(), DateTime.parse(booked.startAt!).toUtc());
    expect(added!.endDate.difference(added!.startDate),
        const Duration(minutes: 30));
    expect(added!.location, contains(booked.branch!.name!));
    expect(added!.description, contains(booked.code!));
    // The reason for the visit stays private.
    expect(added!.description, isNot(contains('Đau gối')));
  });
}
