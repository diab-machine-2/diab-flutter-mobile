import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/medication_order_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_card.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_list_page.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_order_card.dart';

import '../../../helpers/localized_app.dart';

class _Orders extends AppRepository {
  _Orders(this.items);

  /// null = the request fails.
  List<MedicationOrderItem>? items;
  Completer<void>? answer;

  @override
  Future<ApiResult<MedicationOrderResponse>> getMedicationOrders({
    int page = 1,
    int size = 100,
  }) async {
    await answer?.future;
    final items = this.items;
    return items == null
        ? const ApiResult.failure(error: NetworkExceptions.notFound('404'))
        : ApiResult.success(data: MedicationOrderResponse(items: items));
  }
}

/// Counted from today: the tabs split the orders by age.
DateTime _ago(int days) => DateTime.now().subtract(Duration(days: days));
int _at(int days) => _ago(days).millisecondsSinceEpoch ~/ 1000;

final _medicine = MedicationOrderItem(
  id: 'm1',
  ocrType: 'prescription',
  prescriptionName: 'Đơn thuốc tháng 12',
  createDatetime: _at(12),
);
final _lab = MedicationOrderItem(
  id: 'l1',
  ocrType: 'result_clinic',
  diagnose: 'Kiểm tra HbA1c',
  createDatetime: _at(2),
);

void main() {
  setUpAll(initTestLocalization);

  late BookingMockSource source;
  late BookingRepository repository;
  late List<RouteSettings> pushed;

  setUp(() {
    source = BookingMockSource(latency: Duration.zero);
    repository =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
    pushed = [];
  });

  Future<void> book(WidgetTester tester) => tester.runAsync(() async {
        await repository.createAppointment(
          CreateBookingAppointmentRequest(
            clinicId: 'cl-weight',
            branchId: 'br-q2',
            mode: 'offline',
            startAt: '2027-01-07T13:30:00+07:00',
            doctorId: 'dr-ha',
            expectedPrice: 500000,
          ),
          idempotencyKey: 'k',
        );
      });

  Future<void> pump(WidgetTester tester, AppRepository? orders,
      {bool settle = true, TransitionBuilder? builder}) async {
    await pumpLocalized(
      tester,
      builder: builder,
      onGenerateRoute: (settings) {
        pushed.add(settings);
        return MaterialPageRoute(builder: (_) => const SizedBox());
      },
      home: BookingAppointmentListPage(
          repository: repository, orderRepository: orders),
    );
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets('the appointment first, then the orders, newest first',
      (tester) async {
    await book(tester);
    await pump(tester, _Orders([_medicine, _lab]));
    final visit = tester.getTopLeft(find.byType(BookingAppointmentCard)).dy;
    final lab = tester.getTopLeft(find.text('Đặt xét nghiệm')).dy;
    final medicine = tester.getTopLeft(find.text('Mua thuốc')).dy;
    expect(visit < lab && lab < medicine, isTrue);
    expect(find.text('Kiểm tra HbA1c'), findsOneWidget);
    expect(find.text('Đơn thuốc tháng 12'), findsOneWidget);
    final day = DateFormat('dd/MM/yyyy').format(_ago(2));
    expect(find.text('Yêu cầu ngày $day'), findsOneWidget);
    expect(find.text('Đã yêu cầu'), findsNWidgets(2));
  });

  testWidgets('an order over 30 days old is on "Đã qua" only',
      (tester) async {
    MedicationOrderItem order(String name, int days) => MedicationOrderItem(
        ocrType: 'prescription',
        prescriptionName: name,
        createDatetime: _at(days));
    await pump(tester, _Orders([order('cũ', 31), order('mới', 29)]));
    expect(find.text('mới'), findsOneWidget);
    expect(find.text('cũ'), findsNothing);
    await tester.tap(find.text('Đã qua'));
    await tester.pumpAndSettle();
    expect(find.text('cũ'), findsOneWidget);
    expect(find.text('mới'), findsNothing);
  });

  testWidgets('recent orders only: "Đã qua" is empty', (tester) async {
    await pump(tester, _Orders([_medicine]));
    await tester.tap(find.text('Đã qua'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingOrderCard), findsNothing);
    expect(find.text('Chưa có lịch hẹn'), findsOneWidget);
  });

  testWidgets('an order opens its detail', (tester) async {
    await pump(tester, _Orders([_medicine]));
    pushed.clear();
    await tester.tap(find.byType(BookingOrderCard));
    await tester.pumpAndSettle();
    expect(pushed.single.name, NavigatorName.benefit_medication_order_detail);
    expect(pushed.single.arguments, {'order': _medicine});
  });

  testWidgets('orders only: no "Chưa có lịch hẹn"', (tester) async {
    await pump(tester, _Orders([_lab]));
    expect(find.byType(BookingOrderCard), findsOneWidget);
    expect(find.text('Chưa có lịch hẹn'), findsNothing);
    expect(find.text('Đặt lịch khám'), findsOneWidget);
  });

  testWidgets('still loading the orders: not said to be empty',
      (tester) async {
    final orders = _Orders([_lab])..answer = Completer();
    await pump(tester, orders, settle: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Chưa có lịch hẹn'), findsNothing);
    orders.answer!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(BookingOrderCard), findsOneWidget);
  });

  testWidgets('orders failed: said so, retry loads them', (tester) async {
    await book(tester);
    final orders = _Orders(null);
    await pump(tester, orders);
    expect(find.byType(BookingAppointmentCard), findsOneWidget);
    expect(find.text('Chưa tải được đơn thuốc và xét nghiệm'), findsOneWidget);
    orders.items = [_lab];
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingOrderCard), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
  });

  testWidgets('appointments failed: the orders still show', (tester) async {
    await tester.runAsync(repository.bootstrap);
    source.failNext(500, 'booking_error');
    await pump(tester, _Orders([_lab]));
    expect(find.byType(BookingOrderCard), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);
  });

  testWidgets('without an order repository nothing changes', (tester) async {
    await pump(tester, null);
    expect(find.text('Chưa có lịch hẹn'), findsOneWidget);
  });

  testWidgets('320x568, text 1.5: no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      _Orders([_medicine, _lab]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    );
    expect(find.byType(BookingOrderCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
