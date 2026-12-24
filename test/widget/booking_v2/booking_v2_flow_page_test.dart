import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flow_page.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';

import '../../helpers/localized_app.dart';

/// Screen 10: leaving the flow. Mostly driven through the public functions
/// with a given state; "the real page" covers swipe and system back.
void main() {
  setUpAll(initTestLocalization);

  const title = 'Thoát và bỏ thông tin?';
  const withNote = BookingFlowState(mode: BookingMode.offline, note: 'Đau gối');

  late BookingFlowCubit cubit;

  /// A host page with the flow open over it, at its first step.
  Future<void> openFlow(WidgetTester tester, BookingFlowState state) async {
    cubit = BookingFlowCubit(
      BookingRepository(
        source: BookingMockSource(latency: Duration.zero),
        disk: MemoryBookingDiskCache(),
      ),
      initial: state,
    );
    addTearDown(cubit.close);
    Route<void> step(String name) => MaterialPageRoute(
          settings: RouteSettings(name: name),
          builder: (context) => Scaffold(
            body: Column(
              children: [
                Text('step $name'),
                TextButton(
                  onPressed: () => popBookingStep(context),
                  child: const Text('back'),
                ),
                TextButton(
                  onPressed: () => leaveBookingFlow(context),
                  child: const Text('leave'),
                ),
                TextButton(
                  onPressed: () => pushBookingStep(context, BookingStep.clinic),
                  child: const Text('next'),
                ),
              ],
            ),
          ),
        );
    await pumpLocalized(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => BlocProvider.value(
                value: cubit,
                child: Navigator(
                  onGenerateInitialRoutes: (_, __) =>
                      [step(BookingStep.need.name)],
                  onGenerateRoute: (settings) => step(settings.name!),
                ),
              ),
            )),
            child: const Text('host'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pumpAndSettle();
    expect(find.text('step need'), findsOneWidget);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('back on the first step leaves at once with nothing entered',
      (tester) async {
    await openFlow(tester, const BookingFlowState(mode: BookingMode.offline));
    await tap(tester, 'back');
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsNothing);
    expect(find.text('host'), findsOneWidget);
  });

  testWidgets('with input it asks; "Ở lại" stays and keeps the input',
      (tester) async {
    await openFlow(tester, withNote);
    await tap(tester, 'back');
    expect(find.text(title), findsOneWidget);
    expect(find.text('Thông tin đã nhập sẽ không được lưu.'), findsOneWidget);

    await tap(tester, 'Ở lại');
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsOneWidget);
    expect(cubit.state.note, 'Đau gối');
  });

  testWidgets('"Thoát" leaves the whole flow', (tester) async {
    await openFlow(tester, withNote);
    await tap(tester, 'back');
    await tap(tester, 'Thoát');
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsNothing);
    expect(find.text('host'), findsOneWidget);
  });

  testWidgets('a tap outside the dialog stays', (tester) async {
    await openFlow(tester, withNote);
    await tap(tester, 'back');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsOneWidget);
  });

  testWidgets('back to the previous step never asks', (tester) async {
    await openFlow(tester, withNote);
    await tap(tester, 'next');
    expect(find.text('step clinic'), findsOneWidget);
    await tap(tester, 'back');
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsOneWidget);
    expect(cubit.state.note, 'Đau gối');
  });

  testWidgets('leaving from a later step asks too', (tester) async {
    await openFlow(tester, withNote);
    await tap(tester, 'next');
    await tap(tester, 'leave');
    expect(find.text(title), findsOneWidget);
    await tap(tester, 'Thoát');
    expect(find.text('host'), findsOneWidget);
    expect(find.text('step clinic'), findsNothing);
  });

  testWidgets('ignored while the booking is being sent', (tester) async {
    await openFlow(tester, withNote.copyWith(submitting: true));
    await tap(tester, 'back');
    await tap(tester, 'leave');
    expect(find.text(title), findsNothing);
    expect(find.text('step need'), findsOneWidget);
  });

  group('the real page', () {
    /// Opens BookingV2FlowPage over a host and goes to its second step.
    Future<BookingFlowCubit> openPage(WidgetTester tester) async {
      await pumpLocalized(
        tester,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => BookingV2FlowPage(
                mode: BookingMode.offline,
                repository: BookingRepository(
                  source: BookingMockSource(latency: Duration.zero),
                  disk: MemoryBookingDiskCache(),
                ),
              ),
            )),
            child: const Text('host'),
          ),
        ),
      );
      await tap(tester, 'host');
      final step = tester.element(find.byType(BookingStepGuard));
      pushBookingStep(step, BookingStep.clinic);
      await tester.pumpAndSettle();
      // Closed by the page itself.
      return step.read<BookingFlowCubit>();
    }

    /// Steps on the stack: the one below is offstage but kept.
    int steps() =>
        find.byType(BookingStepGuard, skipOffstage: false).evaluate().length;

    testWidgets('swipe-back works, except while the booking is being sent',
        (tester) async {
      Future<void> swipe() async {
        await tester.dragFrom(const Offset(5, 300), const Offset(600, 0));
        await tester.pumpAndSettle();
      }

      final cubit = await openPage(tester);
      expect(steps(), 2);
      cubit.emit(cubit.state.copyWith(submitting: true));
      await tester.pumpAndSettle();
      await swipe();
      expect(steps(), 2);

      cubit.emit(cubit.state.copyWith(submitting: false));
      await tester.pumpAndSettle();
      await swipe();
      expect(steps(), 1);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('system back walks the steps, then asks before leaving',
        (tester) async {
      final cubit = await openPage(tester);
      Future<void> systemBack() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      cubit.emit(cubit.state.copyWith(note: 'Đau gối', submitting: true));
      await tester.pumpAndSettle();
      await systemBack();
      expect(steps(), 2, reason: 'ignored while sending');

      cubit.emit(cubit.state.copyWith(submitting: false));
      await tester.pumpAndSettle();
      await systemBack();
      expect(steps(), 1);
      expect(find.text(title), findsNothing);

      await systemBack();
      expect(find.text(title), findsOneWidget);
      await tap(tester, 'Thoát');
      expect(find.byType(BookingV2FlowPage), findsNothing);
      expect(find.text('host'), findsOneWidget);
    });
  });
}
