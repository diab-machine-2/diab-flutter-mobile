@Tags(['regression'])
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/bloc/nipro/nipro_bloc.dart';

import '../helpers/firebase_test_mocks.dart';
import '../helpers/localized_app.dart';

// First pairing on Android: the phone has never met the meter, so its name can
// be null. That used to throw while parsing and the meter never showed up
// until a second scan.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const events = EventChannel('eventChannelStreamiBle');
  const methods = MethodChannel('iBleSdk');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
  });

  late MockStreamHandlerEventSink sink;
  late NiproBloc bloc;

  setUp(() {
    messenger.setMockMethodCallHandler(methods, (_) async => null);
    messenger.setMockStreamHandler(
        events, MockStreamHandler.inline(onListen: (_, s) => sink = s));
    bloc = NiproBloc()..initialize();
  });
  tearDown(() async {
    await bloc.close();
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(events, null);
  });

  Future<NiproStateListDevice> found(List<Map<String, String?>> data) async {
    await pumpEventQueue();
    sink.success({'event': 'new_device', 'data': data});
    await pumpEventQueue();
    return bloc.state as NiproStateListDevice;
  }

  test('a meter without a name is still listed', () async {
    final state = await found([
      {'address': 'AA:BB', 'name': null},
    ]);
    expect(state.devices.single.address, 'AA:BB');
    expect(state.devices.single.name, isNotEmpty);
  });

  test('a nameless device does not hide the others', () async {
    final state = await found([
      {'address': 'AA:BB', 'name': null},
      {'address': 'CC:DD', 'name': 'NIPRO'},
    ]);
    expect(state.devices.map((d) => d.address), ['AA:BB', 'CC:DD']);
  });

  test('the name replaces the placeholder once advertised', () async {
    await found([
      {'address': 'AA:BB'},
    ]);
    final state = await found([
      {'address': 'AA:BB', 'name': 'NIPRO'},
    ]);
    expect(state.devices.single.name, 'NIPRO');
  });
}
