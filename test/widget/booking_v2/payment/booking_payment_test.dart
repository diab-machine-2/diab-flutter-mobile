import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_cubit.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_gateway.dart';
import 'package:medical/src/widget/booking_v2/payment/booking_payment_page.dart';

import '../../../helpers/localized_app.dart';

class _Gateway implements BookingPaymentGateway {
  final List<String> opened = [];
  BookingGatewayReturn result = BookingGatewayReturn.success;
  bool broken = false;
  FutureOr<void> Function()? onOpen;

  @override
  Future<BookingGatewayReturn> open(String paymentUrl) async {
    opened.add(paymentUrl);
    if (broken) throw PlatformException(code: 'x');
    await onOpen?.call();
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BookingMockSource source;
  late BookingRepository repository;
  late _Gateway gateway;
  late BookingAppointment appointment;
  late DateTime now;

  Future<void> book() async {
    now = DateTime.now();
    source = BookingMockSource(latency: Duration.zero, now: () => now);
    repository = BookingRepository(
        source: source, disk: MemoryBookingDiskCache(), now: () => now);
    gateway = _Gateway();
    await repository.bootstrap();
    appointment = (await repository.createAppointment(
      CreateBookingAppointmentRequest(
        clinicId: 'cl-weight',
        mode: 'online',
        startAt: '2027-01-07T13:30:00+07:00',
        doctorId: 'dr-ha',
        expectedPrice: 500000,
      ),
      idempotencyKey: 'k',
    ))
        .dataOrNull!;
    expect(appointment.status, BookingAppointmentStatus.waitingPayment);
  }

  BookingPaymentCubit make() => BookingPaymentCubit(
        repository,
        gateway,
        appointment,
        returnDelay: Duration.zero,
        pollInterval: const Duration(milliseconds: 1),
        pollLimit: const Duration(milliseconds: 5),
        pendingInterval: const Duration(milliseconds: 5),
      );

  group('cubit', () {
    setUp(book);

    test('paid once the server says so', () async {
      final c = make();
      addTearDown(c.close);
      final seen = <Type>[];
      final sub = c.stream.listen((s) => seen.add(s.runtimeType));
      await c.pay();
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, containsAllInOrder([BookingPaymentConfirming, BookingPaymentPaid]));
      expect((c.state as BookingPaymentPaid).appointment.status,
          BookingAppointmentStatus.confirmed);
    });

    test('VNPAY says success but the server says failed: not paid', () async {
      source.paymentOutcome = 'failed';
      final c = make();
      addTearDown(c.close);
      await c.pay();
      expect(c.state, isA<BookingPaymentFailed>());
    });

    test('no answer in time is "đang xác nhận", then settles by itself',
        () async {
      source.paymentPendingPolls = 12;
      final c = make();
      addTearDown(c.close);
      await c.pay();
      expect(c.state, isA<BookingPaymentPending>());
      await c.stream
          .firstWhere((s) => s is BookingPaymentPaid)
          .timeout(const Duration(seconds: 5));
    });

    test('cancelled: TT1 at once, and a retry opens a new link', () async {
      gateway.result = BookingGatewayReturn.cancelled;
      final c = make();
      addTearDown(c.close);
      source.paymentPendingPolls = 100;
      await c.pay();
      expect(c.state, isA<BookingPaymentFailed>());

      source.paymentPendingPolls = 0;
      gateway.result = BookingGatewayReturn.success;
      // The first try is still unpaid when the retry asks.
      source.paymentOutcome = 'pending';
      gateway.onOpen = () => source.paymentOutcome = 'paid';
      await c.pay();
      expect(gateway.opened.toSet(), hasLength(2));
      expect(c.state, isA<BookingPaymentPaid>());
    });

    test('a retry does not pay twice when the first try went through',
        () async {
      gateway.result = BookingGatewayReturn.cancelled;
      final c = make();
      addTearDown(c.close);
      source.paymentPendingPolls = 1;
      await c.pay();
      expect(c.state, isA<BookingPaymentFailed>());
      await c.pay();
      expect(gateway.opened, hasLength(1));
      expect(c.state, isA<BookingPaymentPaid>());
    });

    test('a retry after the hold is over: "Hết giờ giữ chỗ"', () async {
      gateway.result = BookingGatewayReturn.cancelled;
      source.paymentPendingPolls = 100;
      final c = make();
      addTearDown(c.close);
      await c.pay();
      now = now.add(const Duration(minutes: 11));
      await c.pay();
      expect(gateway.opened, hasLength(1));
      expect(c.state, isA<BookingPaymentHoldExpired>());
    });

    test('no link, or an SDK that does not open, can be retried', () async {
      source.failNext(503, 'booking_payment_unavailable');
      final c = make();
      addTearDown(c.close);
      await c.pay();
      expect((c.state as BookingPaymentOpenError).failure?.code,
          'booking_payment_unavailable');
      gateway.broken = true;
      source.paymentOutcome = 'pending';
      await c.pay();
      expect((c.state as BookingPaymentOpenError).failure, isNull);
    });
  });

  group('VNPAY gateway', () {
    const channel = MethodChannel('paymentGateway');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    Future<void> back(Map<String, dynamic> arguments) =>
        messenger.handlePlatformMessage(
          channel.name,
          channel.codec
              .encodeMethodCall(MethodCall('PaymentBack', arguments)),
          (_) {},
        );

    testWidgets('sends the server URL untouched and maps the codes',
        (tester) async {
      Map<dynamic, dynamic>? sent;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent = call.arguments as Map;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const url = 'https://sandbox.vnpayment.vn/p?vnp_TmnCode=ABC&vnp_TxnRef=1';
      for (final (code, expected) in [
        (0, BookingGatewayReturn.success),
        (24, BookingGatewayReturn.cancelled),
        (99, BookingGatewayReturn.failed),
      ]) {
        BookingGatewayReturn? got;
        unawaited(BookingVnpayGateway().open(url).then((v) => got = v));
        await tester.pump();
        expect(sent!['url'], url);
        expect(sent!['tmnCode'], 'ABC');
        expect(sent!['isSandbox'], isTrue);
        expect(sent!['isSandBox'], isTrue);
        // The bank app opening is not an answer yet.
        await back({'resultCode': 10});
        await tester.pump();
        expect(got, isNull);
        await back({'resultCode': code});
        await tester.pump();
        expect(got, expected);
      }
    });

    for (final (name, bankApp, expected) in [
      (
        'back from a bank app without an answer: unknown',
        true,
        BookingGatewayReturn.unknown
      ),
      (
        'closed with the system back button: cancelled',
        false,
        BookingGatewayReturn.cancelled
      ),
    ]) {
      testWidgets(name, (tester) async {
        messenger.setMockMethodCallHandler(channel, (_) async => true);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        BookingGatewayReturn? got;
        unawaited(BookingVnpayGateway()
            .open('https://pay.vnpay.vn/p')
            .then((v) => got = v));
        await tester.pump();
        if (bankApp) await back({'resultCode': 10});
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pump(const Duration(seconds: 1));
        expect(got, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(got, expected);
      });
    }
  });

  group('page', () {
    setUpAll(initTestLocalization);

    late BookingFlowCubit flow;
    late List<String> pushed;

    Future<void> pumpPage(WidgetTester tester) async {
      pushed = [];
      final payment = make();
      await tester.runAsync(payment.start);
      flow = BookingFlowCubit(
        repository,
        initial: const BookingFlowState(
            mode: BookingMode.online, note: 'Đau gối', booked: true),
      );
      addTearDown(flow.close);
      MaterialPageRoute<void> step(String name) => MaterialPageRoute(
            settings: RouteSettings(name: name),
            builder: (_) => Scaffold(body: Text('step $name')),
          );
      await pumpLocalized(
        tester,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => BlocProvider.value(
                value: flow,
                child: Navigator(
                  onGenerateInitialRoutes: (_, __) => [
                    step('time'),
                    step('review'),
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: 'payment'),
                      builder: (_) => BookingPaymentPage(payment: payment),
                    ),
                  ],
                  onGenerateRoute: (settings) {
                    pushed.add(settings.name!);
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
      // The rings never stop: no pumpAndSettle here.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('paid: HF6', (tester) async {
      await tester.runAsync(book);
      await pumpPage(tester);
      expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
      await tester.tap(find.text('Về trang chủ'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('host'), findsOneWidget);
      expect(find.byType(BookingPaymentPage), findsNothing);
    });

    testWidgets('TT1: countdown, support, no "Đổi phương thức"; back asks',
        (tester) async {
      await tester.runAsync(book);
      gateway.result = BookingGatewayReturn.cancelled;
      source.paymentOutcome = 'pending';
      await pumpPage(tester);
      expect(find.text('Thanh toán không thành công'), findsOneWidget);
      expect(find.textContaining('Giờ 13:30 được giữ cho bạn trong '),
          findsOneWidget);
      expect(find.text('Hỗ trợ'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.textContaining('Đổi phương thức'), findsNothing);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Thoát thanh toán?'), findsOneWidget);
      await tester.tap(find.text('Ở lại'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('the hold runs out: "Đặt lại" opens HF3 with the note kept',
        (tester) async {
      await tester.runAsync(book);
      gateway.result = BookingGatewayReturn.cancelled;
      source.paymentOutcome = 'pending';
      await pumpPage(tester);
      repository.clock.sync(DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 11))
          .toIso8601String());
      now = now.add(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Hết giờ giữ chỗ'), findsOneWidget);
      await tester.tap(find.text('Đặt lại'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(pushed, ['time']);
      expect(flow.state.booked, isFalse);
      expect(flow.state.note, 'Đau gối');
    });

    testWidgets('too many links: "Thử lại" is locked as long as asked',
        (tester) async {
      await tester.runAsync(book);
      source.failNext(429, 'booking_too_many_holds',
          data: {'retryAfterSeconds': 5});
      await pumpPage(tester);
      expect(find.text('Chưa mở được trang thanh toán'), findsOneWidget);
      expect(find.textContaining('Thử lại sau '), findsOneWidget);
      await tester.tap(find.textContaining('Thử lại sau '));
      await tester.pump();
      expect(gateway.opened, isEmpty);

      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('Thử lại sau '), findsNothing);
      await tester.tap(find.text('Thử lại'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(gateway.opened, hasLength(1));
      expect(find.text('Đặt lịch\nthành công'), findsOneWidget);
    });

    testWidgets('too many links, no time given: can retry at once',
        (tester) async {
      await tester.runAsync(book);
      source.failNext(429, 'booking_too_many_holds');
      await pumpPage(tester);
      expect(find.textContaining('Bạn thao tác hơi nhanh'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('no answer yet is not a failure', (tester) async {
      await tester.runAsync(book);
      source.paymentOutcome = 'pending';
      await pumpPage(tester);
      expect(find.text('Đang xác nhận thanh toán'), findsOneWidget);
      expect(find.textContaining('không cần thanh toán lại'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });
  });
}
