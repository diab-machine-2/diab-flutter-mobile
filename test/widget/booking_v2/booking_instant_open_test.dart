import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flow_page.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_clinic_page.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/doctor/booking_doctor_page.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/need/booking_need_page.dart';

import '../../helpers/localized_app.dart';

/// `GET flow` answers only when the test lets it; the rest at once.
class _HeldFlowSource extends BookingMockSource {
  _HeldFlowSource({this.steps, super.latency = Duration.zero});

  /// Replaces the mock's steps.
  final List<String>? steps;
  final _held = <Completer<void>>[];

  void release() {
    for (final c in _held) {
      if (!c.isCompleted) c.complete();
    }
  }

  @override
  Future<dynamic> flow(
      {String? mode, String? specialtyId, String? clinicId}) async {
    final hold = Completer<void>();
    _held.add(hold);
    await hold.future;
    final answer = await super.flow(
        mode: mode, specialtyId: specialtyId, clinicId: clinicId) as Map;
    if (steps == null) return answer;
    return {
      ...answer,
      'data': {...answer['data'] as Map, 'steps': steps},
    };
  }
}

/// Screens never wait for an answer before they open.
void main() {
  setUpAll(initTestLocalization);

  late _HeldFlowSource source;

  Future<void> openFlow(
    WidgetTester tester, {
    _HeldFlowSource? from,
    Future<bool>? entryCheck,
  }) async {
    source = from ?? _HeldFlowSource();
    await pumpLocalized(
      tester,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => BookingV2FlowPage(
              mode: BookingMode.offline,
              entryCheck: entryCheck,
              repository: BookingRepository(
                  source: source, disk: MemoryBookingDiskCache()),
            ),
          )),
          child: const Text('host'),
        ),
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pump();
    // The transition's first visible frame: no time for any answer.
    await tester.pump(const Duration(milliseconds: 16));
  }

  /// The route transition and quick answers, without waiting for spinners.
  Future<void> run(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final spinner = find.byType(CircularProgressIndicator);
  const need = 'Dinh dưỡng';

  group('opening the flow', () {
    testWidgets('HF1 with its skeleton on the first frame, no spinner',
        (tester) async {
      await openFlow(tester,
          from: _HeldFlowSource(latency: const Duration(seconds: 2)));
      expect(find.byType(BookingNeedPage), findsOneWidget);
      expect(find.byType(BookingSkeleton), findsWidgets);
      expect(spinner, findsNothing);
      source.release();
      await run(tester);
      await run(tester);
      await run(tester);
      expect(find.text(need), findsOneWidget);
    });

    testWidgets('the needs show while the flow is still unknown',
        (tester) async {
      await openFlow(tester);
      await run(tester);
      expect(find.text(need), findsOneWidget);
    });

    testWidgets('a flow that starts at another step goes there',
        (tester) async {
      await openFlow(tester,
          from: _HeldFlowSource(steps: ['clinic', 'time', 'review']));
      await run(tester);
      expect(find.byType(BookingNeedPage), findsOneWidget);
      source.release();
      await run(tester);
      expect(find.byType(BookingNeedPage), findsNothing);
      expect(find.byType(BookingClinicPage), findsOneWidget);
    });
  });

  group('picking a need', () {
    testWidgets('a spinner on it until its flow is known, then HF2 once',
        (tester) async {
      await openFlow(tester);
      await run(tester);
      await tester.tap(find.text(need));
      await tester.pump();
      expect(spinner, findsOneWidget);
      // Further taps, also on another need, change nothing.
      await tester.tap(find.text('Đái tháo đường'));
      await tester.pump();
      expect(spinner, findsOneWidget);
      expect(find.byType(BookingClinicPage), findsNothing);

      source.release();
      await run(tester);
      expect(find.byType(BookingClinicPage), findsOneWidget);
      final flow = tester
          .element(find.byType(BookingClinicPage))
          .read<BookingFlowCubit>();
      expect(flow.state.specialty?.id, 'sp-nutrition');
      expect(find.byType(BookingStepGuard, skipOffstage: false),
          findsNWidgets(2));
    });

    testWidgets('leaving while it waits: no error, nothing opens',
        (tester) async {
      await openFlow(tester);
      await run(tester);
      await tester.tap(find.text(need));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await run(tester);
      expect(find.byType(BookingV2FlowPage), findsNothing);
      source.release();
      await run(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('host'), findsOneWidget);
    });

    testWidgets('a server that never answers holds it 5 seconds at most',
        (tester) async {
      await openFlow(tester);
      await run(tester);
      await tester.tap(find.text(need));
      await tester.pump(const Duration(seconds: 6));
      await run(tester);
      expect(find.byType(BookingClinicPage), findsOneWidget);
      source.release();
      await run(tester);
    });

    testWidgets('waits for the entry point\'s check', (tester) async {
      final check = Completer<bool>();
      await openFlow(tester, entryCheck: check.future);
      source.release();
      await run(tester);
      await tester.tap(find.text(need));
      source.release();
      await run(tester);
      source.release();
      await run(tester);
      expect(spinner, findsOneWidget);
      expect(find.byType(BookingClinicPage), findsNothing);

      check.complete(true);
      await run(tester);
      expect(find.byType(BookingClinicPage), findsOneWidget);
    });

    testWidgets('a refused check opens nothing', (tester) async {
      await openFlow(tester, entryCheck: Future.value(false));
      await run(tester);
      source.release();
      await tester.tap(find.text(need));
      await tester.pump();
      source.release();
      await run(tester);
      expect(find.byType(BookingClinicPage), findsNothing);
      expect(spinner, findsNothing);
    });
  });

  group('3d "Khám tại phòng khám"', () {
    /// An online flow with [need] at the bottom, then the offline switch.
    Future<void> switchOffline(WidgetTester tester, _HeldFlowSource from) async {
      source = from;
      final flow = BookingFlowCubit(
        BookingRepository(source: source, disk: MemoryBookingDiskCache()),
        initial: BookingFlowState(
          mode: BookingMode.online,
          specialty: BookingSpecialty(id: 'sp-diabetes'),
        ),
      );
      addTearDown(flow.close);
      Route<void> route(RouteSettings settings) => MaterialPageRoute(
            settings: settings,
            builder: (context) => settings.name == BookingStep.time.name
                ? TextButton(
                    onPressed: () => switchBookingToOffline(context),
                    child: const Text('go offline'),
                  )
                : settings.name == BookingStep.need.name
                    ? const Text('step need')
                    : bookingV2StepPage(BookingStep.fromApi(settings.name)!,
                        arguments: settings.arguments),
          );
      await pumpLocalized(
        tester,
        home: BlocProvider.value(
          value: flow,
          child: Navigator(
            onGenerateInitialRoutes: (_, __) => [
              route(RouteSettings(name: BookingStep.need.name)),
              route(RouteSettings(name: BookingStep.time.name)),
            ],
            onGenerateRoute: route,
          ),
        ),
      );
      await tester.tap(find.text('go offline'));
      await run(tester);
    }

    testWidgets('HF2 at once as a skeleton, then its clinics', (tester) async {
      await switchOffline(tester, _HeldFlowSource());
      expect(find.byType(BookingClinicPendingPage), findsOneWidget);
      expect(find.byType(BookingSkeleton), findsWidgets);
      expect(find.byType(BookingClinicPage), findsNothing);
      expect(find.text('go offline'), findsNothing);

      source.release();
      await run(tester);
      expect(find.byType(BookingClinicPage), findsOneWidget);
      expect(find.byType(BookingSkeleton), findsNothing);
    });

    testWidgets('a flow without a clinic pick goes on to its own next step',
        (tester) async {
      await switchOffline(
          tester,
          _HeldFlowSource(steps: ['need', 'doctor', 'time', 'review']));
      expect(find.byType(BookingClinicPendingPage), findsOneWidget);
      // The mock lists several clinics for this need, so the user still picks.
      source.release();
      await run(tester);
      source.release();
      await run(tester);
      expect(find.byType(BookingClinicPage), findsOneWidget);
      expect(find.byType(BookingDoctorPage), findsNothing);
    });

    testWidgets('one clinic settled by the server: straight to the doctors',
        (tester) async {
      await switchOffline(tester, _OneClinicSource());
      for (var i = 0; i < 3; i++) {
        source.release();
        await run(tester);
      }
      expect(find.byType(BookingClinicPendingPage), findsNothing);
      expect(find.byType(BookingDoctorPage), findsOneWidget);
    });
  });
}

/// The server picked the clinic and its branch: no HF2.
class _OneClinicSource extends _HeldFlowSource {
  @override
  Future<dynamic> flow(
      {String? mode, String? specialtyId, String? clinicId}) async {
    final answer = await super.flow(
        mode: mode, specialtyId: specialtyId, clinicId: clinicId) as Map;
    return {
      ...answer,
      'data': {
        ...answer['data'] as Map,
        'steps': ['need', 'doctor', 'time', 'review'],
        'chooseClinic': false,
        'chooseBranch': false,
        'clinicId': 'cl-weight',
        'branchId': 'br-q2',
      },
    };
  }
}
