@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/utils/app_media_query.dart';
import 'package:medical/src/widget/nipro/roche_connection/data/models/device_info_model.dart';
import 'package:medical/src/widget/nipro/roche_connection/blocs/rocheConnection_cubit.dart';
import 'package:medical/src/widget/nipro/roche_connection/views/scan_device_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/firebase_test_mocks.dart';

// Crashlytics B2 (_ScanDeviceViewState._startScan): FlutterBluePlus.startScan
// was not awaited, so a platform failure (Bluetooth off, no permission)
// escaped the try as an uncaught error; the catch block itself called
// setState without checking mounted; and leaving the screen did not stop
// the platform scan or cancel its listener.

const _channel = MethodChannel('flutter_blue_plus/methods');

void main() {
  final calls = <String>[];
  Future<Object?> Function()? onStartScan;
  Future<Object?> Function()? onStopScan;

  setUpAll(() async {
    await setUpFirebaseMocks();
    SharedPreferences.setMockInitialValues({});
    // Normally set by AppMediaQuery().init(context) at app start.
    AppMediaQuery.deviceSafeAreaTop = 0;
    AppMediaQuery.deviceSafeAreaBottom = 0;
    AppMediaQuery.deviceWidth = 800;
    AppMediaQuery.deviceHeight = 600;
    AppMediaQuery.deviceStatusBar = 56;
    AppMediaQuery.devicePixelRatio = 1;
    AppMediaQuery.deviceHeigthAvailable = 544;
    AppMediaQuery.deviceHeigthBottomAppBar = 60;
  });

  setUp(() {
    calls.clear();
    onStartScan = null;
    onStopScan = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'flutterRestart':
        case 'connectedCount':
          return 0;
        case 'startScan':
          return onStartScan?.call();
        case 'stopScan':
          return onStopScan?.call();
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  Future<void> openScan(WidgetTester tester) async {
    // Wide and tall enough for the test font (Ahem), which is wider than
    // the real one: layout overflow is not what these tests check.
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(home: ScanDeviceView(cubit: _cubit())));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> leave(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  final bluetoothOff = PlatformException(
      code: 'startScan', message: 'bluetooth must be turned on');

  testWidgets('startScan fails (Bluetooth off): handled, no uncaught error',
      (tester) async {
    onStartScan = () async => throw bluetoothOff;
    await openScan(tester);

    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  testWidgets('leaving before startScan fails: no setState after dispose',
      (tester) async {
    onStartScan = () async {
      await Future<void>.delayed(const Duration(seconds: 1));
      throw bluetoothOff;
    };
    await openScan(tester);
    await leave(tester);
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving mid-scan stops the platform scan right away',
      (tester) async {
    await openScan(tester);
    expect(calls, contains('startScan'));
    calls.clear();

    await leave(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(calls, contains('stopScan'));
    expect(tester.takeException(), isNull);
    // Let the plugin's own 25 s scan timeout (if any is left) run out.
    await tester.pump(const Duration(seconds: 30));
  });

  // Crashlytics B3 (_ScanDeviceViewState._btnClose, "Bad state: No
  // element"): each tap on X waited for the disconnect/stopScan and then
  // popped, so taps made while it was slow popped the routes below too.
  testWidgets('tapping close several times pops only the scan screen',
      (tester) async {
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    onStopScan = () => Future<Object?>.delayed(const Duration(seconds: 1));
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const Text('home')));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => ScanDeviceView(cubit: _cubit())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byIcon(Icons.close).first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.text('home'), findsOneWidget);
    expect(find.byType(ScanDeviceView), findsNothing);
    await tester.pump(const Duration(seconds: 30));
  });
}

/// The flow sets the meter info on the cubit before opening the scan screen.
RocheConnectionCubit _cubit() => RocheConnectionCubit()
  ..setDeviceInfo(DeviceInfoModel(
      image: R.drawable.icon_bluetooth,
      imagePin: null,
      name: 'Accu-Chek',
      tutorials: []));
