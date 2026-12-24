import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/need/booking_need_cubit.dart';
import 'package:medical/src/widget/booking_v2/need/booking_need_page.dart';

import '../../../helpers/localized_app.dart';

/// Mock source whose `GET specialties` answers [list] (bootstrap still
/// carries the mock's full list).
class _ListSource extends BookingMockSource {
  _ListSource(this.list) : super(latency: Duration.zero);

  final List<Map<String, dynamic>> list;
  int calls = 0;

  @override
  Future<dynamic> specialties({String? mode}) async {
    calls++;
    await super.specialties(mode: mode); // keeps latency and failNext
    return {
      'meta': {'success': true},
      'data': list,
    };
  }
}

Map<String, dynamic> _sp(String id, String? kind) =>
    {'id': id, 'name': 'name $id', 'kind': kind};

BookingRepository _repo(BookingMockSource source) =>
    BookingRepository(source: source, disk: MemoryBookingDiskCache());

List<String> _ids(List<BookingSpecialty> list) =>
    list.map((s) => s.id).toList();

/// Last need of the mock list, at the bottom of the grid.
const _lastNeed = 'Tăng huyết áp';

void main() {
  setUpAll(initTestLocalization);

  group('BookingNeedCubit', () {
    test('paints the cached list at once, then refreshes from the server',
        () async {
      final source = _ListSource([_sp('fresh', 'normal')]);
      final repo = _repo(source);
      await repo.bootstrap(); // cache: the mock's full list
      final cubit = BookingNeedCubit(repo, BookingMode.offline);
      addTearDown(cubit.close);
      final states = <BookingNeedState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);

      final loading = cubit.load();
      // Synchronously, before the request answers: the cached copy.
      final first = cubit.state as BookingNeedLoaded;
      expect(first.grid.map((s) => s.id), contains('sp-diabetes'));
      expect(source.calls, 1);

      await loading;
      final refreshed = cubit.state as BookingNeedLoaded;
      expect(_ids(refreshed.grid), ['fresh']);
      expect(states.whereType<BookingNeedLoading>(), isEmpty);
    });

    test('an error while the list is shown keeps the list', () async {
      final source = BookingMockSource(latency: Duration.zero);
      final cubit = BookingNeedCubit(_repo(source), BookingMode.offline);
      addTearDown(cubit.close);
      await cubit.load();
      final before = cubit.state as BookingNeedLoaded;

      source.failNext(500, 'booking_error');
      final states = <BookingNeedState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);
      await cubit.retry();

      expect(states, isEmpty);
      expect(cubit.state, same(before));
    });

    test('an error with nothing cached shows the error; retry recovers',
        () async {
      final source = BookingMockSource(latency: Duration.zero)
        ..failNext(503, 'booking_error');
      final cubit = BookingNeedCubit(_repo(source), BookingMode.online);
      addTearDown(cubit.close);
      final states = <BookingNeedState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);

      await cubit.load();
      // Stream listeners hear of the last emit a microtask later.
      await pumpEventQueue();
      expect(states.map((s) => s.runtimeType),
          [BookingNeedLoading, BookingNeedError]);
      expect((cubit.state as BookingNeedError).failure.statusCode, 503);

      await cubit.retry();
      await pumpEventQueue();
      expect(states.skip(2).map((s) => s.runtimeType),
          [BookingNeedLoading, BookingNeedLoaded]);
    });

    test('no needs from the server is the empty state', () async {
      final cubit = BookingNeedCubit(_repo(_ListSource([])), null);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<BookingNeedEmpty>());
    });

    test('general/unsure are not shown, the rest keep the server order',
        () async {
      final cubit = BookingNeedCubit(
        _repo(_ListSource([
          _sp('a', 'normal'),
          _sp('b', 'general'),
          _sp('c', null),
          _sp('d', 'unsure'),
          _sp('e', 'normal'),
        ])),
        BookingMode.offline,
      );
      addTearDown(cubit.close);
      await cubit.load();
      final state = cubit.state as BookingNeedLoaded;
      expect(_ids(state.grid), ['a', 'c', 'e']);
    });

    test('only general/unsure needs is the empty state', () async {
      final cubit = BookingNeedCubit(
        _repo(_ListSource([_sp('b', 'general'), _sp('d', 'unsure')])),
        BookingMode.online,
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<BookingNeedEmpty>());
    });
  });

  group('BookingNeedPage', () {
    late BookingFlowCubit flow;
    late List<String> pushed;

    Future<void> pumpPage(
      WidgetTester tester, {
      BookingMode mode = BookingMode.offline,
      BookingMockSource? source,
      TransitionBuilder? builder,
      bool settle = true,
    }) async {
      pushed = [];
      flow = BookingFlowCubit(
        _repo(source ?? BookingMockSource(latency: Duration.zero)),
        initial: BookingFlowState(mode: mode),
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
                settings: RouteSettings(name: BookingStep.need.name),
                builder: (_) => const BookingNeedPage(),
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
      if (settle) await tester.pumpAndSettle();
    }

    testWidgets('the grid shows the server names, no general card',
        (tester) async {
      await pumpPage(tester);
      expect(find.text('Nhu cầu khám'), findsOneWidget);
      for (final name in ['Đái tháo đường', 'Dinh dưỡng', 'Vận động']) {
        expect(find.text(name), findsOneWidget);
      }
      await tester.scrollUntilVisible(find.text(_lastNeed), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Khám tổng quát / Cần tư vấn'), findsNothing);
    });

    testWidgets('a tap selects the need and pushes the next step once',
        (tester) async {
      await pumpPage(tester);
      final next = BookingFlowState(mode: BookingMode.offline)
          .stepAfter(BookingStep.need)!;

      // Double tap: the second lands before the route has moved.
      await tester.tap(find.text('Dinh dưỡng'));
      await tester.tap(find.text('Dinh dưỡng'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(flow.state.specialty?.id, 'sp-nutrition');
      expect(pushed, [next.name]);
      expect(find.text('step ${next.name}'), findsOneWidget);
    });

    testWidgets('each need is one button labelled with its name, >= 48 high',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPage(tester);
      final item = find.bySemanticsLabel('Dinh dưỡng');
      expect(item, findsOneWidget);
      expect(tester.getSemantics(item).hasFlag(SemanticsFlag.isButton), isTrue);
      final size = tester.getSize(item);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('a skeleton while nothing is cached', (tester) async {
      await pumpPage(
        tester,
        source: BookingMockSource(latency: const Duration(seconds: 1)),
        settle: false,
      );
      await tester.pump();
      expect(find.byType(BookingSkeleton), findsWidgets);
      expect(find.text('Dinh dưỡng'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(BookingSkeleton), findsNothing);
      expect(find.text('Dinh dưỡng'), findsOneWidget);
    });

    testWidgets('error then "Thử lại" loads the list', (tester) async {
      final source = BookingMockSource(latency: Duration.zero)
        ..failNext(500, 'booking_error');
      await pumpPage(tester, source: source);
      expect(find.text('Dinh dưỡng'), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Dinh dưỡng'), findsOneWidget);
    });

    testWidgets('empty list shows the empty state', (tester) async {
      await pumpPage(tester, source: _ListSource([]));
      expect(find.text('Chưa có nhu cầu khám nào'), findsOneWidget);
      expect(find.text('Vui lòng quay lại sau.'), findsOneWidget);
    });

    group('320x568 with text scale 1.5', () {
      Widget largeText(BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          );

      void smallPhone(WidgetTester tester) {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }

      testWidgets('the list does not overflow', (tester) async {
        smallPhone(tester);
        await pumpPage(tester, builder: largeText);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text(_lastNeed), 200,
            scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('the skeleton, error and empty states do not overflow',
          (tester) async {
        smallPhone(tester);
        await pumpPage(
          tester,
          builder: largeText,
          source: BookingMockSource(latency: const Duration(seconds: 1)),
          settle: false,
        );
        await tester.pump();
        expect(find.byType(BookingSkeleton), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        await pumpPage(
          tester,
          builder: largeText,
          source: BookingMockSource(latency: Duration.zero)
            ..failNext(500, 'booking_error'),
        );
        expect(find.text('Thử lại'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await pumpPage(tester, builder: largeText, source: _ListSource([]));
        expect(find.text('Chưa có nhu cầu khám nào'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  });
}
