import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_device_check_cubit.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_device_check_page.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../helpers/localized_app.dart';

class _Devices implements BookingDevices {
  Set<Permission> granted = {Permission.camera, Permission.microphone};
  bool cameraFails = false;
  int opened = 0;
  int released = 0;
  final List<(Permission, bool)> asked = [];

  @override
  Future<bool> allowed(Permission permission, {required bool ask}) async {
    asked.add((permission, ask));
    return granted.contains(permission);
  }

  @override
  Future<BookingCameraPreview?> openCamera() async {
    if (cameraFails) throw StateError('busy');
    opened++;
    return BookingCameraPreview(
      view: const Text('camera view'),
      dispose: () async => released++,
    );
  }
}

void main() {
  setUpAll(initTestLocalization);

  late _Devices devices;
  setUp(() => devices = _Devices());

  Future<void> open(WidgetTester tester) async {
    await pumpLocalized(
      tester,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) =>
                  BookingDeviceCheckPage(config: null, devices: devices))),
          child: const Text('host'),
        ),
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pumpAndSettle();
  }

  testWidgets('both allowed: preview, "Sẵn sàng"; "Xong" lets the camera go',
      (tester) async {
    await open(tester);
    expect(find.text('Kiểm tra camera & mic'), findsOneWidget);
    expect(find.text('camera view'), findsOneWidget);
    expect(find.text('Sẵn sàng'), findsNWidgets(2));
    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    expect(find.text('host'), findsOneWidget);
    expect(devices.released, 1);
  });

  testWidgets('refused: points to the settings; back from them checks again '
      'without asking', (tester) async {
    devices.granted = {Permission.microphone};
    await open(tester);
    expect(find.text('Hình xem trước của bạn'), findsOneWidget);
    expect(find.text('Chưa được cấp quyền'), findsOneWidget);
    expect(find.text('Mở cài đặt'), findsOneWidget);
    expect(find.text('Sẵn sàng'), findsOneWidget);

    devices.granted = {Permission.camera, Permission.microphone};
    devices.asked.clear();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('camera view'), findsOneWidget);
    expect(devices.asked.map((a) => a.$2), everyElement(isFalse));
  });

  testWidgets('a camera in use elsewhere can be tried again', (tester) async {
    devices.cameraFails = true;
    await open(tester);
    expect(find.text('Không mở được'), findsOneWidget);
    devices.cameraFails = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('camera view'), findsOneWidget);
  });

  testWidgets('320x568, text 1.5: nothing overflows', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    devices.granted = {};
    await open(tester);
    expect(tester.takeException(), isNull);
  });
}
