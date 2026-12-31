import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_branch_map.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../helpers/localized_app.dart';

class _FakeMap extends StatefulWidget {
  const _FakeMap({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  setUpAll(initTestLocalization);

  const name = 'Quận 2 – DiaB Bình Trưng';
  const address = '114 Đường số 51, P. Bình Trưng, TP.HCM';
  const sheetTitle = 'Ứng dụng bản đồ';
  const directions = 'Chỉ đường';
  const google = 'Google Maps';
  const apple = 'Apple Maps';
  const failed = 'Không mở được ứng dụng bản đồ.';
  const mapError = 'Không tải được bản đồ';
  const googleUrl =
      'https://www.google.com/maps/dir/?api=1&destination=10.7769,106.7009';

  final branch = BookingBranch(
    id: 'b2',
    name: name,
    address: address,
    latitude: 10.7769,
    longitude: 106.7009,
  );

  late List<(String, LaunchMode)> launched;
  setUp(() => launched = []);

  // The last map asked for, and how many were built.
  late Uri mapUri;
  late int maps;
  late VoidCallback mapReady;
  late VoidCallback mapFailed;
  final defaultView = bookingMapView;
  setUp(() {
    maps = 0;
    bookingMapView = (uri, {required onReady, required onFailed}) {
      mapUri = uri;
      mapReady = onReady;
      mapFailed = onFailed;
      return _FakeMap(onInit: () => maps++);
    };
  });
  tearDown(() => bookingMapView = defaultView);

  Future<bool> Function(Uri, LaunchMode) launcher(
          [Future<bool> Function()? answer]) =>
      (uri, mode) {
        launched.add((uri.toString(), mode));
        return answer?.call() ?? Future.value(true);
      };

  Future<void> pumpMap(
    WidgetTester tester,
    BookingBranch branch, {
    Future<bool> Function()? answer,
    TransitionBuilder? builder,
  }) async {
    await pumpLocalized(
      tester,
      builder: builder,
      home: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  BookingBranchMap(
                    branch: branch,
                    launcher: launcher(answer),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the sheet directly, for a given platform.
  Future<void> openSheet(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.iOS,
    Future<bool> Function()? answer,
  }) async {
    await pumpLocalized(
      tester,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBookingMapAppsSheet(
              context,
              branch: branch,
              launcher: launcher(answer),
              platform: platform,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the map of the branch', (tester) async {
    await pumpMap(tester, branch);
    expect(mapUri.scheme, 'https');
    expect(mapUri.host, 'www.google.com');
    expect(mapUri.queryParameters, {
      'q': '10.7769,106.7009',
      'z': '16',
      'hl': 'vi',
      'output': 'embed',
    });
    expect(find.byType(BookingSkeleton), findsOneWidget);
    expect(find.text(directions), findsOneWidget);

    mapReady();
    await tester.pump();
    expect(find.byType(BookingSkeleton), findsNothing);
    expect(maps, 1);
    // No error once the map is there.
    await tester.pump(const Duration(seconds: 20));
    expect(find.text(mapError), findsNothing);
  });

  testWidgets('a failed map keeps the way there; "Thử lại" reloads',
      (tester) async {
    await pumpMap(tester, branch);
    // The iframe says "loaded" for the error page as well.
    mapReady();
    mapFailed();
    await tester.pump();
    expect(find.text(mapError), findsOneWidget);

    await tester.tap(find.text(directions));
    await tester.pumpAndSettle();
    expect(find.text(sheetTitle), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(maps, 2);
    expect(find.text(mapError), findsNothing);
    expect(find.byType(BookingSkeleton), findsOneWidget);
    mapReady();
    await tester.pump();
    expect(find.byType(BookingSkeleton), findsNothing);
  });

  testWidgets('a map that never answers fails after 15 seconds',
      (tester) async {
    await pumpMap(tester, branch);
    await tester.pump(const Duration(seconds: 14));
    expect(find.text(mapError), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(mapError), findsOneWidget);
  });

  testWidgets('tapping the pill opens the sheet with the branch name',
      (tester) async {
    await pumpMap(tester, branch);
    await tester.tap(find.text(directions));
    await tester.pumpAndSettle();
    expect(find.text(sheetTitle), findsOneWidget);
    expect(find.text(name), findsOneWidget);
    expect(find.text(google), findsOneWidget);

    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(find.text(sheetTitle), findsNothing);
    expect(launched, isEmpty);
  });

  testWidgets('Apple Maps row only on iOS', (tester) async {
    await openSheet(tester, platform: TargetPlatform.android);
    expect(find.text(google), findsOneWidget);
    expect(find.text(apple), findsNothing);

    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    await openSheet(tester, platform: TargetPlatform.iOS);
    expect(find.text(google), findsOneWidget);
    expect(find.text(apple), findsOneWidget);
  });

  testWidgets('Google Maps launches its directions URL and closes the sheet',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text(google));
    await tester.pumpAndSettle();
    expect(launched, [(googleUrl, LaunchMode.externalApplication)]);
    expect(find.text(sheetTitle), findsNothing);
    expect(find.text(failed), findsNothing);
  });

  testWidgets('Apple Maps launches its directions URL and closes the sheet',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text(apple));
    await tester.pumpAndSettle();
    expect(launched, [
      (
        'https://maps.apple.com/?daddr=10.7769,106.7009'
            '&q=${Uri.encodeComponent(name)}',
        LaunchMode.externalApplication,
      ),
    ]);
    expect(Uri.parse(launched.single.$1).queryParameters['q'], name);
    expect(find.text(sheetTitle), findsNothing);
  });

  testWidgets('a refused launch shows the message and keeps the sheet',
      (tester) async {
    await openSheet(tester, answer: () async => false);
    await tester.tap(find.text(google));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(find.text(sheetTitle), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
  });

  testWidgets('a throwing launch shows the message and keeps the sheet',
      (tester) async {
    await openSheet(tester,
        answer: () async => throw PlatformException(code: 'NO_ACTIVITY'));
    await tester.tap(find.text(apple));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(find.text(sheetTitle), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('a branch without coordinates renders nothing', (tester) async {
    await pumpMap(tester, BookingBranch(id: 'x', name: name, address: address));
    expect(maps, 0);
    expect(find.text(directions), findsNothing);
    expect(tester.getSize(find.byType(BookingBranchMap)), Size.zero);
  });

  group('fits 320x568 at text scale 1.5', () {
    Widget scaled(BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        );

    void smallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('map and sheet', (tester) async {
      smallScreen(tester);
      final long = BookingBranch(
        id: 'l',
        name: List.filled(6, name).join(' '),
        address: List.filled(6, address).join(' '),
        latitude: 10.7769,
        longitude: 106.7009,
      );
      await pumpLocalized(
        tester,
        builder: scaled,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              BookingBranchMap(branch: long, launcher: launcher()),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(directions));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(sheetTitle), findsOneWidget);
      await tester.ensureVisible(find.text('Huỷ'));
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.text(sheetTitle), findsNothing);
    });

    testWidgets('error box', (tester) async {
      smallScreen(tester);
      await pumpMap(tester, branch, builder: scaled);
      mapFailed();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text(mapError), findsOneWidget);
    });
  });
}
