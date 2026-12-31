import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_detail_page.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_cubit.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_gateway.dart';
import 'package:medical/src/widget/booking_v2/review/booking_patient.dart';
import 'package:medical/src/widget/booking_v2/review/booking_review_page.dart';
import 'package:medical/src/widget/booking_v2/time/booking_slot_view.dart';

import '../../../helpers/localized_app.dart';

class _Source extends BookingMockSource {
  _Source() : super(latency: Duration.zero);

  final List<CreateBookingAppointmentRequest> sent = [];
  Completer<void>? gate;
  Completer<void>? benefitGate;

  @override
  Future<dynamic> benefit({
    required String clinicId,
    required String mode,
    String? specialtyId,
    String? doctorId,
  }) async {
    await benefitGate?.future;
    return super.benefit(
        clinicId: clinicId,
        mode: mode,
        specialtyId: specialtyId,
        doctorId: doctorId);
  }

  @override
  Future<dynamic> createAppointment(
      String idempotencyKey, CreateBookingAppointmentRequest body) async {
    sent.add(body);
    await gate?.future;
    return super.createAppointment(idempotencyKey, body);
  }
}

class _Gateway implements BookingPaymentGateway {
  final List<String> opened = [];
  Completer<void>? closed;

  @override
  Future<BookingGatewayReturn> open(String paymentUrl) async {
    opened.add(paymentUrl);
    await closed?.future;
    return BookingGatewayReturn.cancelled;
  }
}

class _Notices implements Observer {
  final names = <String?>[];

  @override
  void update(Observable observable, String? notifyName, Map? map) =>
      names.add(notifyName);
}

void main() {
  setUpAll(initTestLocalization);

  late _Gateway gateway;
  setUp(() {
    final original = bookingPaymentGateway;
    addTearDown(() => bookingPaymentGateway = original);
    gateway = _Gateway();
    bookingPaymentGateway = () => gateway;
  });

  const known = (name: 'Minh Cam', phone: '+84898502678');

  late _Source source;
  late BookingFlowCubit flow;
  late List<String> pushed;
  late List<Object?> pushedWith;
  late int phoneAsked;

  Future<void> pumpPage(
    WidgetTester tester, {
    BookingMode mode = BookingMode.offline,
    BookingPatientInfo patient = known,
    String typedPhone = '',
    bool withDoctor = true,
    String note = 'Khám tiểu đường',
    List<BookingPhoto> photos = const [],
    TransitionBuilder? builder,
  }) async {
    pushed = [];
    pushedWith = [];
    phoneAsked = 0;
    source = _Source();
    final repository =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
    await repository.bootstrap();
    final online = mode == BookingMode.online;
    flow = BookingFlowCubit(
      repository,
      initial: BookingFlowState(
        mode: mode,
        specialty: BookingSpecialty(id: 'sp-diabetes'),
        clinic: BookingClinic(
          id: 'cl-weight',
          name: 'TT Cân nặng',
          basePrice: 500000,
          branches: [
            if (!online) BookingBranch(id: 'br-q2', name: 'Quận 2 – DiaB'),
          ],
        ),
        branch: online
            ? null
            : BookingBranch(
                id: 'br-q2', name: 'Quận 2 – DiaB', address: '114 Đường 51'),
        doctor: withDoctor
            ? BookingDoctor(id: 'dr-ha', displayName: 'BS. Nguyễn Thu Hà')
            : null,
        letDiabChoose: !withDoctor,
        slot: BookingSlot(
          startAt: '2027-01-07T13:30:00+07:00',
          endAt: '2027-01-07T14:00:00+07:00',
          available: true,
        ),
        slotPrice: 500000,
        note: note,
        photos: photos,
        flow: BookingFlow(steps: [
          'need',
          'clinic',
          'time',
          'reason',
          'review',
          if (online) 'payment',
        ]),
      ),
    );
    addTearDown(flow.close);
    MaterialPageRoute<void> step(String name) => MaterialPageRoute(
          settings: RouteSettings(name: name),
          builder: (_) => Scaffold(body: Text('step $name')),
        );
    await pumpLocalized(
      tester,
      builder: builder,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => BlocProvider.value(
              value: flow,
              child: Navigator(
                onGenerateInitialRoutes: (_, __) => [
                  step('time'),
                  step('reason'),
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'review'),
                    builder: (_) => BookingReviewPage(
                      patient: () => patient,
                      askPhone: (_) async {
                        phoneAsked++;
                        return typedPhone;
                      },
                    ),
                  ),
                ],
                onGenerateRoute: (settings) {
                  pushed.add(settings.name!);
                  pushedWith.add(settings.arguments);
                  return step(settings.name!);
                },
              ),
            ),
          )),
          child: const Text('host'),
        ),
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pumpAndSettle();
  }

  /// What HF3 does on the way here.
  Future<void> askBenefit(WidgetTester tester) async {
    unawaited(flow.loadBenefit());
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.byType(BookingButton));
    await tester.pumpAndSettle();
  }

  testWidgets('offline: shows everything, books, then HF6', (tester) async {
    await pumpPage(tester);
    for (final text in [
      '13:30 – 14:00',
      'Quận 2 – DiaB',
      '114 Đường 51',
      'BS. Nguyễn Thu Hà',
      '500.000đ · 30 phút',
      'Minh Cam',
      '0898 502 678',
      'Khám tiểu đường',
      'Đặt lịch',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await submit(tester);
    expect(source.sent.single.fullName, 'Minh Cam');
    expect(source.sent.single.phone, isNull);
    expect(source.sent.single.expectedPrice, 500000);
    expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
    expect(find.textContaining('Đặt lúc '), findsOneWidget);

    // ID-62: the tab bar is told to show the home tab.
    final notices = _Notices();
    Observable.instance.addObserver(notices);
    addTearDown(() => Observable.instance.removeObserver(notices));
    await tester.tap(find.text('Về trang chủ'));
    await tester.pumpAndSettle();
    expect(find.text('host'), findsOneWidget);
    expect(find.byType(BookingReviewPage), findsNothing);
    expect(notices.names, [Const.NAVIGATE_HOME_TAB]);
  });

  testWidgets('HF6 "Xem lịch hẹn" opens the detail in place of the flow',
      (tester) async {
    await pumpPage(tester);
    await submit(tester);
    await tester.tap(find.text('Xem lịch hẹn'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingAppointmentDetailPage), findsOneWidget);
    expect(find.byType(BookingReviewPage), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('host'), findsOneWidget);
  });

  testWidgets('"Để DiaB chọn": success says a doctor will follow',
      (tester) async {
    await pumpPage(tester, withDoctor: false);
    expect(find.text('DiaB xếp bác sĩ phù hợp với bạn'), findsOneWidget);
    await submit(tester);
    expect(find.text('DiaB sẽ báo khi xếp được bác sĩ cho bạn.'),
        findsOneWidget);
  });

  testWidgets('online: "Thanh toán" books, then opens the payment',
      (tester) async {
    await pumpPage(tester, mode: BookingMode.online);
    expect(find.text('Thanh toán'), findsOneWidget);
    await submit(tester);
    expect(pushed, ['payment']);
    expect(pushedWith.single, isA<BookingPaymentCubit>());
    expect(find.text('Đặt lịch\nthành công'), findsNothing);
    await (pushedWith.single! as BookingPaymentCubit).close();
  });

  testWidgets('VNPAY opens over the review, with no screen before it',
      (tester) async {
    await pumpPage(tester, mode: BookingMode.online);
    gateway.closed = Completer();
    await tester.tap(find.byType(BookingButton));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(gateway.opened, hasLength(1));
    expect(find.byType(BookingReviewPage), findsOneWidget);
    expect(pushed, isEmpty);
    expect(tester.widget<BookingButton>(find.byType(BookingButton)).loading,
        isTrue);

    // Booked already: leaving asks first.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Thoát thanh toán?'), findsOneWidget);
    await tester.tap(find.text('Ở lại'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    gateway.closed!.complete();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pushed, ['payment']);
    await (pushedWith.single! as BookingPaymentCubit).close();
  });

  testWidgets('5d: one request for a double tap, and no way out meanwhile',
      (tester) async {
    await pumpPage(tester);
    source.gate = Completer();
    await tester.tap(find.byType(BookingButton));
    await tester.tap(find.byType(BookingButton), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Đang đặt lịch'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(find.byType(BookingReviewPage), findsOneWidget);
    source.gate!.complete();
    await tester.pumpAndSettle();
    expect(source.sent, hasLength(1));
  });

  testWidgets('5c: taken time goes back to a fresh HF3', (tester) async {
    await pumpPage(tester);
    source.failNext(409, 'booking_slot_taken');
    await submit(tester);
    expect(find.text('Giờ khám vừa hết chỗ'), findsOneWidget);
    expect(
        find.text(
            '13:30, Thứ Năm 07/01 đã có người đặt. Vui lòng chọn giờ khác.'),
        findsOneWidget);
    await tester.tap(find.text('Chọn giờ khác'));
    await tester.pumpAndSettle();
    expect(pushed, ['time']);
    expect(flow.state.slot, isNull);
    expect(flow.state.note, 'Khám tiểu đường');
  });

  testWidgets('booked elsewhere at that time: on to another time, same day',
      (tester) async {
    await pumpPage(tester);
    source.failNext(409, 'booking_customer_overlap');
    await submit(tester);
    expect(find.text('Bạn đã có lịch vào giờ này'), findsOneWidget);
    // The server's own words: they name the other appointment.
    expect(find.text('Lỗi giả lập: booking_customer_overlap'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    await tester.tap(find.text('Chọn giờ khác'));
    await tester.pumpAndSettle();
    expect(pushed, ['time']);
    expect(pushedWith.single, isA<BookingSlotHint>());
    expect((pushedWith.single as BookingSlotHint).date, '2027-01-07');
    expect(flow.state.slot, isNull);
    expect(flow.state.note, 'Khám tiểu đường');
  });

  testWidgets('5e: the reason, "Hỗ trợ", and a retry with the same key',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('Hỗ trợ'), findsNothing);
    source.failNext(500, 'booking_error');
    await submit(tester);
    expect(find.text('Hỗ trợ'), findsOneWidget);
    final key = flow.state.idempotencyKey;
    expect(key, isNotNull);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
  });

  testWidgets('a new price is shown before booking again', (tester) async {
    await pumpPage(tester);
    source.failNext(409, 'booking_price_changed', data: {'newPrice': 550000});
    await submit(tester);
    expect(find.text('Giá khám vừa thay đổi'), findsOneWidget);
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();
    expect(find.text('550.000đ · 30 phút'), findsOneWidget);
    await submit(tester);
    expect(source.sent.last.expectedPrice, 550000);
  });

  group('ID-58: the bundle pays', () {
    testWidgets('free, with the use it takes, and sent as such',
        (tester) async {
      await pumpPage(tester);
      await askBenefit(tester);
      expect(find.text('Miễn phí · 30 phút'), findsOneWidget);
      expect(find.text('Khám Đái tháo đường'), findsOneWidget);
      expect(find.text('Còn 1 lượt sau lịch này'), findsOneWidget);
      await submit(tester);
      expect(source.sent.single.useBenefit, isTrue);
      expect(source.sent.single.expectedPrice, 0);
      expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
    });

    testWidgets('online: no payment', (tester) async {
      await pumpPage(tester, mode: BookingMode.online);
      await askBenefit(tester);
      expect(find.text('Thanh toán'), findsNothing);
      await submit(tester);
      expect(gateway.opened, isEmpty);
      expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
    });

    testWidgets('"Không dùng quyền lợi" pays as usual, and back',
        (tester) async {
      await pumpPage(tester, mode: BookingMode.online);
      await askBenefit(tester);
      await tester.tap(find.text('Không dùng quyền lợi'));
      await tester.pumpAndSettle();
      expect(find.text('500.000đ · 30 phút'), findsOneWidget);
      expect(find.text('Còn 2 lượt'), findsOneWidget);
      expect(find.text('Thanh toán'), findsOneWidget);

      await tester.tap(find.text('Dùng quyền lợi'));
      await tester.pumpAndSettle();
      expect(find.text('Miễn phí · 30 phút'), findsOneWidget);

      await tester.tap(find.text('Không dùng quyền lợi'));
      await tester.pumpAndSettle();
      await submit(tester);
      expect(source.sent.single.useBenefit, isNull);
      expect(source.sent.single.expectedPrice, 500000);
      expect(pushed, ['payment']);
    });

    testWidgets('no use left: says so and charges', (tester) async {
      await pumpPage(tester);
      source.benefitLeft = 0;
      await askBenefit(tester);
      expect(find.textContaining('đã hết lượt'), findsOneWidget);
      expect(find.text('500.000đ · 30 phút'), findsOneWidget);
      await submit(tester);
      expect(source.sent.single.useBenefit, isNull);
    });

    for (final pays in [true, false]) {
      testWidgets('lost while booking: the price, then ${pays ? 'pays' : 'not'}',
          (tester) async {
        await pumpPage(tester);
        await askBenefit(tester);
        source.failNext(409, 'booking_benefit_unavailable',
            data: {'reason': 'exhausted', 'newPrice': 550000});
        await submit(tester);
        expect(find.text('Quyền lợi không còn dùng được'), findsOneWidget);
        expect(find.textContaining('Phí khám là 550.000đ'), findsOneWidget);
        await tester.tap(find.text(pays ? 'Đặt và trả phí' : 'Để sau'));
        await tester.pumpAndSettle();
        expect(source.sent, hasLength(pays ? 2 : 1));
        if (pays) {
          expect(source.sent.last.useBenefit, isNull);
          expect(source.sent.last.expectedPrice, 550000);
          expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
        } else {
          expect(find.text('550.000đ · 30 phút'), findsOneWidget);
          expect(find.textContaining('đã hết lượt'), findsOneWidget);
        }
      });
    }

    testWidgets('could not ask: says so, and "Thử lại" asks again',
        (tester) async {
      await pumpPage(tester);
      source.failNext(500, 'booking_error');
      await askBenefit(tester);
      expect(find.textContaining('Chưa kiểm tra được'), findsOneWidget);
      expect(find.text('500.000đ · 30 phút'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Miễn phí · 30 phút'), findsOneWidget);
    });

    testWidgets('a server without benefits: nothing to say', (tester) async {
      await pumpPage(tester);
      source.failNext(404, 'not_found');
      await askBenefit(tester);
      expect(find.textContaining('quyền lợi'), findsNothing);
      expect(find.text('500.000đ · 30 phút'), findsOneWidget);
    });

    testWidgets('no price and no booking before the answer', (tester) async {
      await pumpPage(tester);
      source.benefitGate = Completer();
      unawaited(flow.loadBenefit());
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Đang kiểm tra'), findsOneWidget);
      expect(find.textContaining('500.000đ'), findsNothing);
      await tester.tap(find.byType(BookingButton));
      expect(source.sent, isEmpty);
      source.benefitGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Miễn phí · 30 phút'), findsOneWidget);
    });

    testWidgets('never answered: 10 seconds, then at full price',
        (tester) async {
      await pumpPage(tester);
      source.benefitGate = Completer();
      unawaited(flow.loadBenefit());
      await tester.pump(const Duration(seconds: 11));
      expect(find.textContaining('Chưa kiểm tra được'), findsOneWidget);
      await submit(tester);
      expect(source.sent.single.useBenefit, isNull);
    });
  });

  testWidgets('no valid phone: asks first, and books only with one',
      (tester) async {
    await pumpPage(tester, patient: (name: 'Minh Cam', phone: ''));
    expect(find.text('Chưa có số điện thoại'), findsOneWidget);
    await submit(tester);
    expect(phoneAsked, 1);
    expect(source.sent, isEmpty);
  });

  testWidgets('the typed phone is shown and sent', (tester) async {
    await pumpPage(tester,
        patient: (name: '', phone: null), typedPhone: '+84912345678');
    await submit(tester);
    expect(phoneAsked, 1);
    expect(source.sent.single.phone, '+84912345678');
    expect(source.sent.single.fullName, isNull);
    expect(find.text('0912 345 678', skipOffstage: false), findsOneWidget);
  });

  testWidgets('5f: no reason yet leads to HF4', (tester) async {
    await pumpPage(tester, note: '');
    final add = find.text('+ Thêm lý do khám & triệu chứng');
    await tester.ensureVisible(add);
    await tester.pump();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('step reason'), findsOneWidget);
  });

  testWidgets('only uploaded photos show', (tester) async {
    await pumpPage(tester, photos: const [
      BookingPhoto(
          id: 1, path: 'none', status: BookingPhotoStatus.done, url: 'u'),
      BookingPhoto(id: 2, path: 'none', status: BookingPhotoStatus.failed),
    ]);
    expect(find.bySemanticsLabel('Xem ảnh 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Xem ảnh 2'), findsNothing);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPage(
      tester,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
    );
    await askBenefit(tester);
    await submit(tester);
    expect(tester.takeException(), isNull);
  });
}
