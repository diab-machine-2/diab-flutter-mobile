@Tags(['regression'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/nipro/roche_connection/glucose_readings_submit.dart';

// Crashlytics A3 (GlucoseClient.postGlucoseInputs): the client throws on any
// failure (it never returns false), and submitSyncDataNew() had no try, so
// the error escaped, no failure message was shown and the button stayed
// usable with nothing happening. These tests pin the contract the screen now
// relies on.

void main() {
  late List<Object> errors;
  late int afterSuccessCalls;

  setUp(() {
    errors = [];
    afterSuccessCalls = 0;
  });

  Future<bool> run({
    required Future<bool> Function() post,
    Future<void> Function()? afterSuccess,
  }) =>
      submitGlucoseReadings(
        post: post,
        afterSuccess: afterSuccess ?? () async => afterSuccessCalls++,
        onError: (e, _) => errors.add(e),
      );

  test('post throws: failure, error recorded, cache step not run', () async {
    final ok = await run(post: () async => throw 'Không có kết nối mạng');

    expect(ok, isFalse);
    expect(errors, ['Không có kết nối mạng']);
    expect(afterSuccessCalls, 0);
  });

  test('post returns false: failure, cache step not run', () async {
    final ok = await run(post: () async => false);

    expect(ok, isFalse);
    expect(errors, isEmpty);
    expect(afterSuccessCalls, 0);
  });

  test('post succeeds: success, cache step run once', () async {
    final ok = await run(post: () async => true);

    expect(ok, isTrue);
    expect(afterSuccessCalls, 1);
    expect(errors, isEmpty);
  });

  test('cache step throws after a saved post: still success, error recorded',
      () async {
    final ok = await run(
      post: () async => true,
      afterSuccess: () async => throw StateError('prefs'),
    );

    expect(ok, isTrue);
    expect(errors.single, isA<StateError>());
  });
}
