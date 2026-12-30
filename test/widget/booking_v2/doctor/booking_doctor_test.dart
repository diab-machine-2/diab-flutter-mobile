import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/doctor/booking_doctor_cubit.dart';
import 'package:medical/src/widget/booking_v2/doctor/booking_doctor_page.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/time/booking_slot_view.dart';

import '../../../helpers/localized_app.dart';

Map<String, dynamic> _doctorJson(
  String id,
  String name, {
  List<Map<String, dynamic>> sessions = const [],
  String? next,
  bool visited = false,
}) =>
    {
      'id': id,
      'fullName': name,
      'displayName': 'BS. $name',
      'yearsExperience': 14,
      'onlinePrice': 500000,
      'offlinePrice': 500000,
      'durationMinutes': 30,
      'specialties': [
        {'id': 'sp-diabetes', 'name': 'Đái tháo đường'},
      ],
      'nextAvailableAt': next,
      'nextSessions': sessions,
      'visitedBefore': visited,
    };

/// Fixed doctors, so the test does not depend on today's date.
class _DoctorSource extends BookingMockSource {
  _DoctorSource({this.list}) : super(latency: Duration.zero);

  final List<Map<String, dynamic>>? list;

  /// `specialtyId` of every request.
  final askedNeeds = <String?>[];

  @override
  Future<dynamic> doctors({
    String? clinicId,
    String? mode,
    String? branchId,
    String? specialtyId,
  }) async {
    askedNeeds.add(specialtyId);
    return {
      'meta': {'success': true},
      'data': list ??
          [
            _doctorJson(
              'dr-ha',
              'Nguyễn Thu Hà',
              visited: true,
              next: '2027-01-07T13:30:00+07:00',
              sessions: [
                {'date': '2027-01-07', 'period': 'afternoon', 'availableCount': 5},
                {'date': '2027-01-08', 'period': 'morning', 'availableCount': 6},
              ],
            ),
            _doctorJson('dr-khoa', 'Trần Minh Khoa'),
          ],
    };
  }
}

final _clinic = BookingClinic(id: 'cl-weight', supportsOnline: true);

BookingFlow _flow(String doctorChoice) => BookingFlow(
      doctorChoice: doctorChoice,
      steps: const ['need', 'clinic', 'doctor', 'time', 'reason', 'review'],
    );

void main() {
  setUpAll(initTestLocalization);

  late BookingFlowCubit flow;
  late List<RouteSettings> pushed;

  Future<void> pumpPage(
    WidgetTester tester, {
    String doctorChoice = 'customer',
    BookingMockSource? source,
    TransitionBuilder? builder,
  }) async {
    pushed = [];
    flow = BookingFlowCubit(
      BookingRepository(
        source: source ?? _DoctorSource(),
        disk: MemoryBookingDiskCache(),
      ),
      initial: BookingFlowState(
        mode: BookingMode.online,
        specialty: BookingSpecialty(id: 'sp-diabetes'),
        clinic: _clinic,
        flow: _flow(doctorChoice),
      ),
    );
    addTearDown(flow.close);
    await pumpLocalized(
      tester,
      builder: builder,
      home: BlocProvider.value(
        value: flow,
        child: Navigator(
          key: UniqueKey(),
          onGenerateInitialRoutes: (_, __) => [
            MaterialPageRoute<void>(
              settings: RouteSettings(name: BookingStep.doctor.name),
              builder: (_) => const BookingDoctorPage(),
            ),
          ],
          onGenerateRoute: (settings) {
            pushed.add(settings);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => Scaffold(body: Text('step ${settings.name}')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists the doctors, with "Để DiaB chọn" when customer chooses',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('Chọn bác sĩ'), findsOneWidget);
    expect(find.text('Để DiaB chọn'), findsOneWidget);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(find.text('Đã khám'), findsOneWidget);
    expect(find.text('14 năm kinh nghiệm'), findsNWidgets(2));
    expect(find.textContaining('500.000đ'), findsNWidgets(2));
    expect(find.textContaining('Sớm nhất: 13:30'), findsOneWidget);
    expect(find.text('Chưa có giờ trống trong 30 ngày tới'), findsOneWidget,
        reason: 'Khoa has no free time');
    expect(find.text('Tiếp tục'), findsNothing, reason: 'no continue button');
  });

  testWidgets('"Để DiaB chọn" is hidden when a doctor is required',
      (tester) async {
    await pumpPage(tester, doctorChoice: 'required');
    expect(find.text('Để DiaB chọn'), findsNothing);
  });

  testWidgets('a tap opens the sessions; "Chọn" opens HF3 on that session',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('Chọn'), findsNothing);
    await tester.tap(find.text('BS. Nguyễn Thu Hà'));
    await tester.pumpAndSettle();
    expect(find.text('Buổi khám còn trống'), findsOneWidget);
    expect(find.text('5 giờ trống'), findsOneWidget);
    expect(find.text('Chọn'), findsNWidgets(2));

    await tester.tap(find.text('Chọn').last);
    await tester.pumpAndSettle();
    expect(flow.state.doctor?.id, 'dr-ha');
    expect(pushed.map((s) => s.name), [BookingStep.time.name]);
    final hint = pushed.single.arguments as BookingSlotHint;
    expect(hint.date, '2027-01-08');
    expect(hint.period, BookingDayPeriod.morning);
  });

  testWidgets('"Xem ngày khác" opens HF3 without a session', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('BS. Nguyễn Thu Hà'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem ngày khác'));
    await tester.pumpAndSettle();
    expect(flow.state.doctor?.id, 'dr-ha');
    expect(pushed.single.name, BookingStep.time.name);
    expect(pushed.single.arguments, isNull);
  });

  testWidgets('a doctor without free time has no session nor other days',
      (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('BS. Trần Minh Khoa'));
    await tester.pumpAndSettle();
    expect(find.text('Xem ngày khác'), findsNothing);
    expect(find.text('Chưa có giờ trống trong 30 ngày tới'), findsOneWidget);
  });

  testWidgets('"Để DiaB chọn" goes straight to HF3', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('Để DiaB chọn'));
    await tester.pumpAndSettle();
    expect(flow.state.letDiabChoose, isTrue);
    expect(flow.state.doctor, isNull);
    expect(pushed.single.name, BookingStep.time.name);
  });

  testWidgets('no doctor: the empty state, "Để DiaB chọn" still offered',
      (tester) async {
    await pumpPage(tester, source: _DoctorSource(list: const []));
    expect(find.text('Chưa có bác sĩ phù hợp'), findsOneWidget);
    expect(find.text('Để DiaB chọn'), findsOneWidget);
    expect(find.textContaining('chọn “Để DiaB chọn”'), findsOneWidget);
    expect(find.text('Vui lòng quay lại sau'), findsNothing);
  });

  testWidgets('320x568, text 1.5: the open card does not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPage(
      tester,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    );
    await tester.tap(find.text('BS. Nguyễn Thu Hà'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  // ID-59: narrowing by the need hid the branch's doctors tagged with other
  // specialties, and the page said there was no doctor.
  test('the cubit asks with the clinic, mode and branch, not the need',
      () async {
    final source = _DoctorSource();
    final repo =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
    final cubit = BookingDoctorCubit(repo,
        clinicId: 'cl-weight', mode: BookingMode.offline, branchId: 'br-1');
    addTearDown(cubit.close);
    await cubit.load();
    expect((cubit.state as BookingDoctorLoaded).doctors.map((d) => d.id),
        ['dr-ha', 'dr-khoa']);
    expect(
        repo.peekDoctors(
            clinicId: 'cl-weight',
            mode: BookingMode.offline,
            branchId: 'br-1'),
        isNotNull);
    expect(source.askedNeeds, [null]);
  });
}
