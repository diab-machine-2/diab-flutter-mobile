import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/time/booking_slot_view.dart';
import 'package:medical/src/widget/booking_v2/time/booking_time_page.dart';

import '../../../helpers/localized_app.dart';

Map<String, dynamic> _slot(String date, String hhmm,
        {bool available = true, String? reason}) =>
    {
      'startAt': '${date}T$hhmm:00+07:00',
      'endAt': null,
      'available': available,
      'unavailableReason': reason,
    };

/// 2027-01-07 is a Thursday (T5), 2027-01-08 a Friday (T6).
class _SlotSource extends BookingMockSource {
  _SlotSource({this.empty = false}) : super(latency: Duration.zero);

  final bool empty;

  @override
  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  }) async =>
      {
        'meta': {'success': true},
        'data': {
          'price': 500000,
          'durationMinutes': 30,
          'days': empty
              ? []
              : [
                  {
                    'date': '2027-01-06',
                    'slots': [
                      _slot('2027-01-06', '08:00',
                          available: false, reason: 'full'),
                    ],
                  },
                  {
                    'date': '2027-01-07',
                    'slots': [
                      _slot('2027-01-07', '08:00',
                          available: false, reason: 'past'),
                      _slot('2027-01-07', '10:00',
                          available: false, reason: 'zoom_full'),
                      _slot('2027-01-07', '13:30'),
                      _slot('2027-01-07', '14:00'),
                    ],
                  },
                  {
                    'date': '2027-01-08',
                    'slots': [
                      _slot('2027-01-08', '09:00'),
                      _slot('2027-01-08', '09:30',
                          available: false, reason: 'full'),
                      _slot('2027-01-08', '15:00'),
                    ],
                  },
                ],
        },
      };
}

void main() {
  setUpAll(initTestLocalization);

  late BookingFlowCubit flow;
  late List<String> pushed;

  Future<void> pumpPage(
    WidgetTester tester, {
    BookingSlotHint? hint,
    bool empty = false,
    TransitionBuilder? builder,
    BookingMode mode = BookingMode.online,
    bool withDoctor = true,
    List<String> below = const [],
  }) async {
    pushed = [];
    flow = BookingFlowCubit(
      BookingRepository(
        source: _SlotSource(empty: empty),
        disk: MemoryBookingDiskCache(),
      ),
      initial: BookingFlowState(
        mode: mode,
        specialty: BookingSpecialty(id: 'sp-diabetes'),
        clinic: BookingClinic(
          id: 'cl-weight',
          supportsOnline: true,
          supportsOffline: true,
          branches: [BookingBranch(id: 'br-q2'), BookingBranch(id: 'br-q7')],
        ),
        doctor: withDoctor
            ? BookingDoctor(id: 'dr-ha', displayName: 'BS. Nguyễn Thu Hà')
            : null,
        flow: BookingFlow(
          doctorChoice: 'customer',
          steps: const ['need', 'clinic', 'doctor', 'time', 'reason'],
        ),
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
            for (final name in below)
              MaterialPageRoute<void>(
                settings: RouteSettings(name: name),
                builder: (_) => Scaffold(body: Text('step $name')),
              ),
            MaterialPageRoute<void>(
              settings: RouteSettings(name: BookingStep.time.name),
              builder: (_) => BookingTimePage(hint: hint),
            ),
          ],
          onGenerateRoute: (settings) {
            pushed.add(settings.name!);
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

  String? picked() => flow.state.slot?.startAt.substring(0, 16);

  testWidgets('no session: the earliest free time is selected', (tester) async {
    await pumpPage(tester);
    expect(find.text('Thời gian khám'), findsOneWidget);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(picked(), '2027-01-07T13:30');
    expect(flow.state.slotPrice, 500000);
    expect(find.text('Chọn 13:30, T5 07/01'), findsOneWidget);
  });

  testWidgets('3d: a day with nothing free is not on the strip',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('06/01'), findsNothing);
    expect(find.text('07/01'), findsOneWidget);
    expect(find.text('08/01'), findsOneWidget);
  });

  testWidgets('3c: zoom_full hidden, past greyed out, groups by half-day',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('10:00'), findsNothing);
    expect(find.text('08:00'), findsNothing,
        reason: 'Sáng has nothing to pick: the whole group is hidden');
    expect(find.text('Sáng'), findsNothing);
    expect(find.text('Chiều'), findsOneWidget);
  });

  testWidgets('a session from HF2c opens on its earliest time',
      (tester) async {
    await pumpPage(tester,
        hint: const BookingSlotHint(
            date: '2027-01-08', period: BookingDayPeriod.afternoon));
    expect(picked(), '2027-01-08T15:00');
    expect(find.text('Chọn 15:00, T6 08/01'), findsOneWidget);
  });

  testWidgets('a day tap selects its earliest; a full time does nothing',
      (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('08/01'));
    await tester.pumpAndSettle();
    expect(picked(), '2027-01-08T09:00');
    await tester.tap(find.text('09:30'));
    await tester.pumpAndSettle();
    expect(picked(), '2027-01-08T09:00', reason: '09:30 is full');
    await tester.tap(find.text('15:00'));
    await tester.pumpAndSettle();
    expect(picked(), '2027-01-08T15:00');
  });

  testWidgets('the button goes to the next server step', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byType(BookingButton));
    await tester.pumpAndSettle();
    expect(pushed, [BookingStep.reason.name]);
    // ID-58: asked on the way, so HF5 opens with the answer.
    expect(flow.state.benefit, isNotNull);
  });

  testWidgets('3c: the doctor is full, "Chọn bác sĩ khác" goes back to HF2c',
      (tester) async {
    await pumpPage(tester,
        empty: true, below: [BookingStep.need.name, BookingStep.doctor.name]);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(find.text('Bác sĩ chưa có giờ trống trong 30 ngày tới'),
        findsOneWidget);
    expect(flow.state.slot, isNull);
    await tester.tap(find.text('Chọn bác sĩ khác'));
    await tester.pumpAndSettle();
    expect(find.text('step doctor'), findsOneWidget);
    expect(flow.state.specialty?.id, 'sp-diabetes');
    expect(flow.state.clinic?.id, 'cl-weight');
  });

  testWidgets('3d online without a doctor: "Khám tại phòng khám" goes offline',
      (tester) async {
    await pumpPage(tester,
        empty: true,
        withDoctor: false,
        below: [BookingStep.need.name, BookingStep.clinic.name]);
    expect(find.text('Chưa có giờ trống trong 30 ngày tới'), findsOneWidget);
    expect(find.text('Đặt lịch khám tại phòng khám.'), findsOneWidget);
    await tester.tap(find.text('Khám tại phòng khám'));
    await tester.pumpAndSettle();
    expect(flow.state.mode, BookingMode.offline);
    expect(flow.state.specialty?.id, 'sp-diabetes', reason: 'need kept');
    expect(flow.state.clinic, isNull);
    expect(pushed.last, BookingStep.clinic.name);
  });

  testWidgets('3d offline: "Chọn chi nhánh khác" goes back to HF2',
      (tester) async {
    await pumpPage(tester,
        empty: true,
        mode: BookingMode.offline,
        below: [BookingStep.need.name, BookingStep.clinic.name]);
    expect(find.text('Chọn chi nhánh khác để đặt lịch.'), findsOneWidget);
    await tester.tap(find.text('Chọn chi nhánh khác'));
    await tester.pumpAndSettle();
    expect(find.text('step clinic'), findsOneWidget);
  });

  testWidgets('320x568, text 1.5: no overflow', (tester) async {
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
    expect(tester.takeException(), isNull);
  });
}
