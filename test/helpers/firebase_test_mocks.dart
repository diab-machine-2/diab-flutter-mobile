import 'package:firebase_core/firebase_core.dart';
// Transitive dependency (not in dev_dependencies); used only for the official
// Firebase core test mocks, as in firebase_remote_config_init_test.dart.
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The official core mock, plus the plugin constant Crashlytics asserts on
/// when `FirebaseCrashlytics.instance` is first used.
class _CoreHostApi extends MockFirebaseApp {
  @override
  Future<List<PigeonInitializeResponse?>> initializeCore() async {
    return [
      PigeonInitializeResponse(
        name: defaultFirebaseAppName,
        options: PigeonFirebaseOptions(
          apiKey: '123',
          projectId: '123',
          appId: '123',
          messagingSenderId: '123',
        ),
        pluginConstants: {
          'plugins.flutter.io/firebase_crashlytics': {
            'isCrashlyticsCollectionEnabled': true,
          },
        },
      ),
    ];
  }
}

/// Lets widget code that calls `TrackingManager` (Analytics screen views,
/// Crashlytics `recordError`) run in a test: a mocked default Firebase app,
/// and the Analytics and Crashlytics method channels answer every call with
/// `null` instead of throwing MissingPluginException.
///
/// Call once per test file, in `setUpAll`.
Future<void> setUpFirebaseMocks() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setup(_CoreHostApi());
  await Firebase.initializeApp();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'plugins.flutter.io/firebase_analytics',
    'plugins.flutter.io/firebase_crashlytics',
  ]) {
    messenger.setMockMethodCallHandler(
        MethodChannel(name), (MethodCall call) async => null);
  }
}
