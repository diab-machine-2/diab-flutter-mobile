import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/clinic/booking_branch_map.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../helpers/localized_app.dart';

/// Never touches the network: every load fails, and counts itself.
class _FailingImage extends ImageProvider<_FailingImage> {
  int loads = 0;

  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_FailingImage key, ImageDecoderCallback _) {
    loads++;
    return OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(StateError('offline')));
  }
}

/// Never finishes loading.
class _PendingImage extends ImageProvider<_PendingImage> {
  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_PendingImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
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

  final defaultImage = bookingStaticMapImage;
  tearDown(() => bookingStaticMapImage = defaultImage);

  Future<bool> Function(Uri, LaunchMode) launcher(
          [Future<bool> Function()? answer]) =>
      (uri, mode) {
        launched.add((uri.toString(), mode));
        return answer?.call() ?? Future.value(true);
      };

  Future<void> pumpMap(
    WidgetTester tester,
    BookingBranch branch, {
    bool staticMap = false,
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
                    staticMap: staticMap,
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

  test('static map is off unless BOOKING_STATIC_MAP is defined', () {
    expect(kBookingStaticMapEnabled, isFalse);
  });

  testWidgets('compact mode shows the address and the "Chỉ đường" pill',
      (tester) async {
    await pumpMap(tester, branch);
    expect(find.text(address), findsOneWidget);
    expect(find.text(directions), findsOneWidget);
    expect(find.byType(Image), findsNothing);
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

  testWidgets('a branch without coordinates renders nothing in both modes',
      (tester) async {
    final noPoint = BookingBranch(id: 'x', name: name, address: address);
    for (final staticMap in [false, true]) {
      await pumpMap(tester, noPoint, staticMap: staticMap);
      expect(find.text(address), findsNothing);
      expect(find.text(directions), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(
        tester.getSize(find.byType(BookingBranchMap)),
        Size.zero,
      );
    }
  });

  group('static map', () {
    test('URL centres one marker on the branch, zoom 15, scale 2', () {
      final uri = bookingStaticMapUri(branch, const Size(343, 140));
      final q = uri.queryParameters;
      expect(uri.scheme, 'https');
      expect(uri.host, 'maps.googleapis.com');
      expect(uri.path, '/maps/api/staticmap');
      expect(q['center'], '10.7769,106.7009');
      expect(q['markers'], '10.7769,106.7009');
      expect(q['zoom'], '15');
      expect(q['scale'], '2');
      expect(q['size'], '343x140');
      expect(q['key']?.isNotEmpty, isTrue);
    });

    test('URL caps each side at 640', () {
      final uri = bookingStaticMapUri(branch, const Size(1024.4, 900));
      expect(uri.queryParameters['size'], '640x640');
    });

    testWidgets('sizes the URL from the layout width and shows a skeleton',
        (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final asked = <Uri>[];
      bookingStaticMapImage = (uri) {
        asked.add(uri);
        return _PendingImage();
      };
      await pumpMap(tester, branch, staticMap: true);
      expect(asked.last.queryParameters['size'], '368x140');
      expect(asked.last.queryParameters['center'], '10.7769,106.7009');
      expect(find.text(mapError), findsNothing);
      expect(find.byType(BookingSkeleton), findsOneWidget);
    });

    testWidgets('a failed map shows the error box; "Thử lại" reloads',
        (tester) async {
      final image = _FailingImage();
      bookingStaticMapImage = (_) => image;
      await pumpMap(tester, branch, staticMap: true);
      expect(find.text(mapError), findsOneWidget);
      expect(find.text(directions), findsNothing);
      expect(image.loads, 1);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(image.loads, 2);
      expect(find.text(mapError), findsOneWidget);
      expect(launched, isEmpty);
    });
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

    testWidgets('compact block and sheet', (tester) async {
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
              BookingBranchMap(
                  branch: long, staticMap: false, launcher: launcher()),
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

    testWidgets('static error box', (tester) async {
      smallScreen(tester);
      bookingStaticMapImage = (_) => _FailingImage();
      await pumpMap(tester, branch, staticMap: true, builder: scaled);
      expect(tester.takeException(), isNull);
      expect(find.text(mapError), findsOneWidget);
    });
  });
}
