import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/common/booking_stars.dart';
import 'package:medical/src/widget/booking_v2/doctor/booking_doctor_page.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';

import '../../../helpers/localized_app.dart';

Map<String, dynamic> _doctor({
  String? bio,
  bool details = false,
  List<Map<String, dynamic>>? reviews,
  String? next = '2027-01-07T13:30:00+07:00',
}) =>
    {
      'id': 'dr-ha',
      'displayName': 'BS. Nguyễn Thu Hà',
      'yearsExperience': 14,
      'onlinePrice': 500000,
      'offlinePrice': 300000,
      'durationMinutes': 30,
      'specialties': [
        {'id': 'sp-1', 'name': 'Nội tiết'},
        {'id': 'sp-2', 'name': 'Đái tháo đường'},
      ],
      'nextAvailableAt': next,
      'reviews': reviews,
      if (details) ...{
        'bio': bio ?? 'Bác sĩ nội tiết.',
        'languages': ['Tiếng Việt', 'English'],
        'education': [
          {'major': 'Nội tiết', 'school': 'ĐH Y Dược TP.HCM'},
          {'major': 'Đa khoa', 'school': null},
        ],
      },
    };

class _Source extends BookingMockSource {
  _Source({this.listed, this.detail}) : super(latency: Duration.zero);

  final Map<String, dynamic>? listed;

  /// null = the request fails.
  Map<String, dynamic>? detail;
  int detailCalls = 0;

  @override
  Future<dynamic> doctors({
    String? clinicId,
    String? mode,
    String? branchId,
    String? specialtyId,
  }) async =>
      {
        'meta': {'success': true},
        'data': [listed ?? _doctor()],
      };

  @override
  Future<dynamic> doctor(String id) async {
    detailCalls++;
    final data = detail;
    if (data == null) throw Exception('down');
    return {
      'meta': {'success': true},
      'data': data,
    };
  }
}

void main() {
  setUpAll(initTestLocalization);

  late BookingFlowCubit flow;
  late List<RouteSettings> pushed;

  /// HF2c, then a tap on "Xem hồ sơ".
  Future<void> openProfile(WidgetTester tester, _Source source,
      {TransitionBuilder? builder}) async {
    pushed = [];
    flow = BookingFlowCubit(
      BookingRepository(source: source, disk: MemoryBookingDiskCache()),
      initial: BookingFlowState(
        mode: BookingMode.online,
        specialty: BookingSpecialty(id: 'sp-1'),
        clinic: BookingClinic(id: 'cl-1', supportsOnline: true),
        flow: BookingFlow(
          doctorChoice: 'customer',
          steps: const ['need', 'clinic', 'doctor', 'time', 'reason', 'review'],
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
    await tester.ensureVisible(find.text('Xem hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem hồ sơ'));
    await tester.pumpAndSettle();
  }

  BookingButton chooseButton(WidgetTester tester) =>
      tester.widget(find.widgetWithText(BookingButton, 'Chọn bác sĩ này'));

  testWidgets('shows the profile and the price of the chosen mode',
      (tester) async {
    await openProfile(tester, _Source(detail: _doctor(details: true)));
    expect(find.text('Bác sĩ'), findsOneWidget);
    expect(find.text('Bác sĩ nội tiết.'), findsOneWidget);
    expect(find.text('Xem thêm'), findsNothing, reason: 'short bio');
    expect(find.text('Chuyên môn'), findsOneWidget);
    expect(find.text('Nội tiết · ĐH Y Dược TP.HCM'), findsOneWidget);
    expect(find.text('Đa khoa'), findsOneWidget, reason: 'no school, no dot');
    expect(find.text('Tiếng Việt · English'), findsOneWidget);
    expect(find.text('500.000đ'), findsOneWidget);
    expect(find.text('30 phút'), findsOneWidget);
    expect(find.text('Đánh giá'), findsNothing);
  });

  testWidgets('reviews show once the server returns some', (tester) async {
    await openProfile(
      tester,
      _Source(
        detail: _doctor(details: true, reviews: [
          {'score': 4, 'label': 'Tốt', 'comment': 'Tư vấn chi tiết.'},
          {'score': 5, 'label': null, 'comment': null},
          {'score': null, 'label': null, 'comment': ' '},
        ]),
      ),
    );
    await tester.ensureVisible(find.byType(BookingStars).last);
    expect(find.text('Đánh giá'), findsOneWidget);
    expect(find.text('Tốt'), findsOneWidget);
    expect(find.text('Tư vấn chi tiết.'), findsOneWidget);
    expect(find.byType(BookingStars), findsNWidgets(2),
        reason: 'an empty review is left out');
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(9));
  });

  testWidgets('an empty review list hides the part', (tester) async {
    await openProfile(
        tester, _Source(detail: _doctor(details: true, reviews: [])));
    expect(find.text('Đào tạo'), findsOneWidget);
    expect(find.text('Đánh giá'), findsNothing);
  });

  testWidgets('"Chọn bác sĩ này" picks the doctor and opens HF3',
      (tester) async {
    await openProfile(tester, _Source(detail: _doctor(details: true)));
    await tester.tap(find.text('Chọn bác sĩ này'));
    await tester.pumpAndSettle();
    expect(flow.state.doctor?.id, 'dr-ha');
    expect(pushed.map((s) => s.name), [BookingStep.time.name]);
  });

  testWidgets('back returns to the list without picking', (tester) async {
    await openProfile(tester, _Source(detail: _doctor(details: true)));
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Chọn bác sĩ'), findsOneWidget);
    expect(flow.state.doctor, isNull);
    expect(pushed, isEmpty);
  });

  testWidgets('a long bio opens and closes', (tester) async {
    await openProfile(tester,
        _Source(detail: _doctor(details: true, bio: 'Nội tiết ' * 80)));
    await tester.tap(find.text('Xem thêm'));
    await tester.pumpAndSettle();
    expect(find.text('Thu gọn'), findsOneWidget);
  });

  testWidgets('no free time: the button is off and says why', (tester) async {
    await openProfile(
        tester,
        _Source(
          listed: _doctor(next: null),
          detail: _doctor(details: true, next: null),
        ));
    expect(chooseButton(tester).onPressed, isNull);
    expect(find.text('Chưa có giờ trống trong 30 ngày tới'), findsOneWidget);
  });

  testWidgets('failed request: retry loads it, the doctor can still be picked',
      (tester) async {
    final source = _Source();
    await openProfile(tester, source);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(chooseButton(tester).onPressed, isNotNull);
    source.detail = _doctor(details: true);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(source.detailCalls, 2);
    expect(find.text('Đào tạo'), findsOneWidget);
  });

  testWidgets('failed request: details from the list stay', (tester) async {
    await openProfile(tester, _Source(listed: _doctor(details: true)));
    expect(find.text('Đào tạo'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
  });

  testWidgets('320x568, text 1.5: no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openProfile(
      tester,
      _Source(detail: _doctor(details: true, next: null)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    );
    expect(find.text('Chọn bác sĩ này'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
