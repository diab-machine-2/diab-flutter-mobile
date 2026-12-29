import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_branch_sort.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_clinic_cubit.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_clinic_page.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/common/booking_stars.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';

import '../../../helpers/localized_app.dart';

/// Mock without any clinic for the need (empty state).
class _EmptySource extends BookingMockSource {
  _EmptySource() : super(latency: Duration.zero);

  @override
  Future<dynamic> clinics({String? specialtyId, String? mode}) async =>
      <dynamic>[];
}

/// The flow of a clinic answers late (the rest at once).
class _SlowFlowSource extends BookingMockSource {
  _SlowFlowSource() : super(latency: Duration.zero);

  @override
  Future<dynamic> flow(
      {String? mode, String? specialtyId, String? clinicId}) async {
    if (clinicId != null)
      await Future<void>.delayed(const Duration(seconds: 1));
    return super.flow(mode: mode, specialtyId: specialtyId, clinicId: clinicId);
  }
}

/// The branches' schedules cannot be read while [broken].
class _BrokenSchedules extends BookingMockSource {
  _BrokenSchedules() : super(latency: Duration.zero);

  bool broken = true;
  final List<String?> asked = [];

  @override
  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  }) {
    asked.add(branchId);
    if (broken) failNext(503, 'booking_timesheet_unavailable');
    return super.slots(
        clinicId: clinicId, mode: mode, branchId: branchId, days: days);
  }
}

/// Next to "Quận 1 – DiaB Bến Nghé" in the mock.
const _nearQ1 = BookingLatLng(10.7790, 106.7010);

final _diabetes = BookingSpecialty(id: 'sp-diabetes', name: 'Đái tháo đường');

BookingRepository _repo([BookingMockSource? source]) => BookingRepository(
      source: source ?? BookingMockSource(latency: Duration.zero),
      disk: MemoryBookingDiskCache(),
    );

void main() {
  setUpAll(initTestLocalization);

  group('BookingClinicCubit', () {
    test('a warm cache paints at once, then the list refreshes', () async {
      final repo = _repo();
      await repo.clinics(specialtyId: 'sp-diabetes', mode: BookingMode.offline);
      final cubit = BookingClinicCubit(repo,
          mode: BookingMode.offline, specialtyId: 'sp-diabetes');
      addTearDown(cubit.close);
      final loading = cubit.load();
      expect(cubit.state, isA<BookingClinicLoaded>(),
          reason: 'no skeleton when cached');
      await loading;
      final ids = (cubit.state as BookingClinicLoaded).clinics.map((c) => c.id);
      expect(ids, ['cl-weight', 'cl-solo'], reason: 'offline clinics only');
    });

    test('online lists the clinics that take online bookings', () async {
      final cubit = BookingClinicCubit(_repo(),
          mode: BookingMode.online, specialtyId: 'sp-diabetes');
      addTearDown(cubit.close);
      await cubit.load();
      final loaded = cubit.state as BookingClinicLoaded;
      expect(loaded.clinics.map((c) => c.id), ['cl-weight', 'cl-endo']);
      expect(loaded.clinics.first.branches, isEmpty);
    });

    test('an error with nothing on screen shows the error; retry recovers',
        () async {
      final source = BookingMockSource(latency: Duration.zero)
        ..failNext(500, 'booking_error');
      final cubit = BookingClinicCubit(_repo(source),
          mode: BookingMode.offline, specialtyId: 'sp-diabetes');
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<BookingClinicError>());
      await cubit.retry();
      expect(cubit.state, isA<BookingClinicLoaded>());
    });

    test('a failed refresh keeps the list already on screen', () async {
      final source = BookingMockSource(latency: Duration.zero);
      final cubit = BookingClinicCubit(_repo(source),
          mode: BookingMode.offline, specialtyId: 'sp-diabetes');
      addTearDown(cubit.close);
      await cubit.load();
      source.failNext(500, 'booking_error');
      await cubit.load(force: true);
      expect(cubit.state, isA<BookingClinicLoaded>());
    });

    test('no clinic for the need: empty', () async {
      final cubit = BookingClinicCubit(_repo(_EmptySource()),
          mode: BookingMode.offline, specialtyId: 'sp-diabetes');
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<BookingClinicEmpty>());
    });

    test('offline asks for the position once and sorts branches by it',
        () async {
      var asked = 0;
      final cubit = BookingClinicCubit(_repo(),
          mode: BookingMode.offline,
          specialtyId: 'sp-diabetes',
          askLocation: true, locate: () async {
        asked++;
        return _nearQ1;
      });
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.load(force: true);
      expect(asked, 1);
      final loaded = cubit.state as BookingClinicLoaded;
      final weight = loaded.clinics.first;
      expect(loaded.showsDistance(weight), isTrue);
      final order = loaded.branchesOf(weight).map((i) => i.branch.id).toList();
      expect(order.first, 'br-q1', reason: 'nearest open branch first');
      expect(order.sublist(2), ['br-anphu', 'br-q7'],
          reason: 'full and closed branches last');
      expect(loaded.branchesOf(weight).first.distanceKm, lessThan(1));
    });

    test('refused (null): server order, no distance', () async {
      final cubit = BookingClinicCubit(_repo(),
          mode: BookingMode.offline,
          specialtyId: 'sp-diabetes',
          askLocation: true,
          locate: () async => null);
      addTearDown(cubit.close);
      await cubit.load();
      final loaded = cubit.state as BookingClinicLoaded;
      final weight = loaded.clinics.first;
      expect(loaded.showsDistance(weight), isFalse);
      expect(loaded.branchesOf(weight).map((i) => i.branch.id).take(2),
          ['br-q1', 'br-q2']);
    });

    test('online and flows without the location step never ask', () async {
      var asked = 0;
      Future<BookingLatLng?> locate() async {
        asked++;
        return _nearQ1;
      }

      final online = BookingClinicCubit(_repo(),
          mode: BookingMode.online, askLocation: true, locate: locate);
      final noStep = BookingClinicCubit(_repo(),
          mode: BookingMode.offline, askLocation: false, locate: locate);
      addTearDown(online.close);
      addTearDown(noStep.close);
      await online.load();
      await noStep.load();
      expect(asked, 0);
    });
  });

  group('helpers', () {
    test('specialty line shows two names, then how many more', () {
      BookingNamedRef ref(String n) => BookingNamedRef(id: n, name: n);
      expect(
        bookingClinicSpecialtyLine(BookingClinic(
            id: 'c', specialties: [ref('Nội tiết'), ref('ĐTĐ'), ref('A')])),
        'Nội tiết · ĐTĐ · +1',
      );
      expect(
        bookingClinicSpecialtyLine(
            BookingClinic(id: 'c', specialties: [ref('Nội tiết')])),
        'Nội tiết',
      );
    });

    test('distance uses the locale separator', () {
      expect(bookingDistanceNumber(1.234, 'vi'), '1,2');
      expect(bookingDistanceNumber(1.25, 'en'), '1.3');
    });

    test('initials from the last two words', () {
      expect(bookingClinicInitials('Phòng khám Nội tiết Minh Anh'), 'MA');
      expect(bookingClinicInitials('Ánh'), 'Á');
      expect(bookingClinicInitials(null), '');
    });
  });

  group('HF2 page', () {
    late BookingFlowCubit flow;
    late List<String> pushed;

    Future<void> openPage(
      WidgetTester tester, {
      BookingMode mode = BookingMode.offline,
      BookingMockSource? source,
      BookingLocator? locate,
      BookingFlowState? initial,
      TransitionBuilder? builder,
      bool settle = true,
    }) async {
      pushed = [];
      flow = BookingFlowCubit(
        _repo(source),
        initial: initial ?? BookingFlowState(mode: mode, specialty: _diabetes),
      );
      addTearDown(flow.close);
      await pumpLocalized(
        tester,
        builder: builder,
        home: BlocProvider.value(
          value: flow,
          child: Navigator(
            onGenerateRoute: (settings) {
              if (settings.name != '/') pushed.add(settings.name!);
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => settings.name == '/'
                    ? BookingClinicPage(locate: locate ?? () async => null)
                    : Text('step ${settings.name}'),
              );
            },
          ),
        ),
      );
      if (settle) await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String text) async {
      // Cards below an open branch list are not built until scrolled to.
      if (find.text(text).evaluate().isEmpty) {
        await tester.scrollUntilVisible(find.text(text).first, 200,
            scrollable: find.byType(Scrollable).first);
      }
      await tester.ensureVisible(find.text(text).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    bool buttonEnabled(WidgetTester tester, String label) =>
        tester
            .widget<BookingButton>(find.widgetWithText(BookingButton, label))
            .onPressed !=
        null;

    testWidgets('stars only for a clinic with a rating', (tester) async {
      await openPage(tester, mode: BookingMode.online);
      expect(find.text('TT Cân nặng'), findsOneWidget);
      expect(find.text('Phòng khám Nội tiết DiaB'), findsOneWidget);
      expect(find.byType(BookingStars), findsOneWidget);
      expect(find.text('5,0 (126)'), findsOneWidget);
    });

    testWidgets('online: pick a clinic, then go on', (tester) async {
      await openPage(tester, mode: BookingMode.online);
      expect(find.text('Phòng khám trực tuyến'), findsOneWidget);
      expect(find.text('Chọn phòng khám'), findsOneWidget);
      expect(buttonEnabled(tester, 'Chọn phòng khám'), isFalse);

      await tap(tester, 'TT Cân nặng');
      expect(flow.state.clinic?.id, 'cl-weight');
      expect(buttonEnabled(tester, 'Chọn phòng khám'), isTrue);

      await tap(tester, 'Chọn phòng khám');
      expect(pushed, ['doctor']);
    });

    testWidgets(
        'offline: branches open in place; closed or full ones are '
        'greyed out and cannot be picked (2c, 2d, 2i)', (tester) async {
      await openPage(tester);
      expect(find.text('Phòng khám'), findsOneWidget);
      expect(find.text('4 chi nhánh'), findsOneWidget);
      expect(find.text('Quận 2 – DiaB Bình Trưng'), findsNothing);

      await tap(tester, 'TT Cân nặng');
      expect(find.text('Chi nhánh'), findsOneWidget);
      expect(find.text('Quận 2 – DiaB Bình Trưng'), findsOneWidget);
      expect(find.text('Tạm đóng'), findsOneWidget);
      expect(find.text('Hết lịch'), findsOneWidget);
      expect(find.text('Chọn chi nhánh'), findsOneWidget);
      expect(buttonEnabled(tester, 'Chọn chi nhánh'), isFalse, reason: '2c');

      await tap(tester, 'Quận 7 – DiaB Phú Mỹ Hưng');
      await tap(tester, 'Quận 2 – DiaB An Phú');
      expect(flow.state.branch, isNull);

      await tap(tester, 'Quận 2 – DiaB Bình Trưng');
      expect(flow.state.clinic?.id, 'cl-weight');
      expect(flow.state.branch?.id, 'br-q2');
      expect(buttonEnabled(tester, 'Chọn chi nhánh'), isTrue);

      await tap(tester, 'Chọn chi nhánh');
      expect(pushed, ['doctor']);
    });

    testWidgets(
        'ID-44: a schedule that did not load is not "Hết lịch", and can be '
        'asked again', (tester) async {
      final source = _BrokenSchedules();
      await openPage(tester, source: source);
      await tap(tester, 'TT Cân nặng');
      expect(source.asked, ['br-anphu'],
          reason: 'only the open branch without a next free time');
      expect(find.text('Chưa tải được lịch'), findsOneWidget);
      expect(find.text('Hết lịch'), findsNothing);
      expect(find.text('Tạm đóng'), findsOneWidget);

      source.broken = false;
      await tap(tester, 'Thử lại');
      expect(find.text('Chưa tải được lịch'), findsNothing);
      expect(find.text('Hết lịch'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(source.asked, hasLength(2));
    });

    testWidgets('2j: a clinic without branches is picked straight away',
        (tester) async {
      await openPage(tester);
      await tap(tester, 'Phòng khám Nội tiết Minh Anh');
      expect(flow.state.clinic?.id, 'cl-solo');
      expect(flow.state.branch, isNull);
      expect(find.text('Chọn phòng khám'), findsOneWidget);
      expect(buttonEnabled(tester, 'Chọn phòng khám'), isTrue);
      expect(find.text('MA'), findsOneWidget, reason: 'initials without logo');
    });

    testWidgets('picking another clinic drops the branch of the first',
        (tester) async {
      await openPage(tester);
      await tap(tester, 'TT Cân nặng');
      await tap(tester, 'Quận 2 – DiaB Bình Trưng');
      await tap(tester, 'Phòng khám Nội tiết Minh Anh');
      expect(flow.state.clinic?.id, 'cl-solo');
      expect(flow.state.branch, isNull);
      expect(find.text('Quận 2 – DiaB Bình Trưng'), findsNothing,
          reason: 'the open list closes');
    });

    testWidgets('2g: with a position, "Chi nhánh gần bạn" and distances',
        (tester) async {
      await openPage(tester, locate: () async => _nearQ1);
      await tap(tester, 'TT Cân nặng');
      expect(find.text('Chi nhánh gần bạn'), findsOneWidget);
      expect(find.textContaining(' km'), findsWidgets);
      final q1 = tester.getTopLeft(find.text('Quận 1 – DiaB Bến Nghé')).dy;
      final q2 = tester.getTopLeft(find.text('Quận 2 – DiaB Bình Trưng')).dy;
      expect(q1, lessThan(q2));
    });

    testWidgets('back from a later step shows the picked branch again',
        (tester) async {
      final repo = _repo();
      final clinic = (await repo.clinics(
              specialtyId: 'sp-diabetes', mode: BookingMode.offline))
          .dataOrNull!
          .first;
      await openPage(
        tester,
        initial: BookingFlowState(
          mode: BookingMode.offline,
          specialty: _diabetes,
          clinic: clinic,
          branch: clinic.branchById('br-q2'),
        ),
      );
      expect(find.text('Quận 2 – DiaB Bình Trưng'), findsOneWidget);
      expect(flow.state.branch?.id, 'br-q2');
    });

    testWidgets(
        'a shut list still shows the picked branch, and the button '
        'waits while another clinic is open', (tester) async {
      await openPage(tester);
      await tap(tester, 'TT Cân nặng');
      await tap(tester, 'Quận 2 – DiaB Bình Trưng');
      await tap(tester, 'TT Cân nặng');
      expect(find.text('Quận 2 – DiaB Bình Trưng'), findsOneWidget,
          reason: 'the card names the pick');
      expect(find.text('4 chi nhánh'), findsNothing);
      expect(buttonEnabled(tester, 'Chọn chi nhánh'), isTrue);
    });

    testWidgets('a picked branch that became full cannot be booked',
        (tester) async {
      final clinic = (await _repo()
              .clinics(specialtyId: 'sp-diabetes', mode: BookingMode.offline))
          .dataOrNull!
          .first;
      await openPage(tester,
          initial: BookingFlowState(
            mode: BookingMode.offline,
            specialty: _diabetes,
            clinic: clinic,
            branch: clinic.branchById('br-anphu'),
          ));
      expect(buttonEnabled(tester, 'Chọn chi nhánh'), isFalse);
    });

    testWidgets('no going on while the flow of the pick is on its way',
        (tester) async {
      await openPage(tester,
          mode: BookingMode.online, source: _SlowFlowSource());
      await tester.tap(find.text('TT Cân nặng'));
      await tester.pump();
      expect(flow.state.flowPending, isTrue);
      expect(buttonEnabled(tester, 'Chọn phòng khám'), isFalse);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Chọn phòng khám'), isTrue);
    });

    testWidgets('2f: grey blocks while loading', (tester) async {
      await openPage(tester,
          source: BookingMockSource(latency: const Duration(seconds: 2)),
          settle: false);
      expect(find.byType(BookingCardSkeleton), findsWidgets);
      expect(find.text('TT Cân nặng'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(BookingCardSkeleton), findsNothing);
      expect(find.text('TT Cân nặng'), findsOneWidget);
    });

    testWidgets('error then retry', (tester) async {
      final source = BookingMockSource(latency: Duration.zero)
        ..failNext(500, 'booking_error');
      await openPage(tester, source: source);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Chọn phòng khám'), findsNothing,
          reason: 'no bottom button without a list');
      await tap(tester, 'Thử lại');
      expect(find.text('TT Cân nặng'), findsOneWidget);
    });

    testWidgets('empty', (tester) async {
      await openPage(tester, source: _EmptySource());
      expect(find.text('Chưa có phòng khám phù hợp'), findsOneWidget);
    });

    testWidgets('320x568 at 1.5x text: open branch list does not overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openPage(
        tester,
        locate: () async => _nearQ1,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      );
      await tap(tester, 'TT Cân nặng');
      await tester.tap(find.text('Quận 2 – DiaB Bình Trưng'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
