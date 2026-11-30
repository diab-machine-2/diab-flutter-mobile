import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/force_update/force_update_cubit.dart';

/// Scriptable dependencies for [ForceUpdateCubit] (it takes plain functions,
/// so no mocking library is needed).
class _Deps {
  String? current = '2.5.1';

  /// MIN_*_STORE_VERSION (blocking).
  String? required = '2.6.0';

  /// *_STORE_VERSION (soft). Null by default so the hard-update tests below
  /// aren't affected.
  String? recommended;
  Object? requiredThrows;
  int currentCalls = 0;
  int requiredCalls = 0;
  int refreshCalls = 0;
  final List<String> callOrder = [];

  Duration remindAfter = const Duration(hours: 72);
  DateTime now = DateTime(2026, 12, 1, 9);
  SoftUpdateSnooze? snooze;
  int snoozeWrites = 0;

  /// When set, currentVersion() waits on this before returning.
  Completer<void>? gateCurrent;

  ForceUpdateCubit build({
    Future<void> Function()? waitUntilReady,
    bool withRefresh = true,
  }) {
    return ForceUpdateCubit(
      currentVersion: () async {
        currentCalls++;
        callOrder.add('current');
        if (gateCurrent != null) await gateCurrent!.future;
        return current;
      },
      minimumVersion: () {
        requiredCalls++;
        callOrder.add('required');
        if (requiredThrows != null) throw requiredThrows!;
        return required;
      },
      recommendedVersion: () => recommended,
      remindAfter: () => remindAfter,
      readSnooze: () => snooze,
      writeSnooze: (s) async {
        snoozeWrites++;
        snooze = s;
      },
      now: () => now,
      waitUntilReady: waitUntilReady,
      refreshRemote: withRefresh
          ? () async {
              refreshCalls++;
              callOrder.add('refresh');
            }
          : null,
    );
  }
}

/// Collects every state emitted by [cubit] while [body] runs.
Future<List<ForceUpdateState>> _record(
    ForceUpdateCubit cubit, Future<void> Function() body) async {
  final states = <ForceUpdateState>[];
  final sub = cubit.stream.listen(states.add);
  await body();
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  return states;
}

/// The cubit reports swallowed errors via `TrackingManager.recordError`, which
/// calls `FirebaseCrashlytics.instance` (no Firebase app in unit tests) and
/// fails asynchronously, unawaited. Run [body] in a guarded zone so that
/// plugin failure doesn't fail the test; callers assert on the captured list.
Future<List<Object>> _guarded(Future<void> Function() body) async {
  final errors = <Object>[];
  final done = Completer<void>();
  runZonedGuarded(() async {
    await body();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    done.complete();
  }, (e, _) => errors.add(e));
  await done.future;
  return errors;
}

void main() {
  group('ForceUpdateCubit.start()', () {
    test('required > current => ForceUpdateRequired(trimmed required version)',
        () async {
      final deps = _Deps()..required = ' 2.6.0 ';
      final cubit = deps.build();
      final states = await _record(cubit, cubit.start);
      expect(states, [
        isA<ForceUpdateRequired>()
            .having((s) => s.requiredVersion, 'requiredVersion', '2.6.0'),
      ]);
      await cubit.close();
    });

    test('required == current => ForceUpdateNotRequired', () async {
      final deps = _Deps()..required = '2.5.1';
      final cubit = deps.build();
      final states = await _record(cubit, cubit.start);
      expect(states, [isA<ForceUpdateNotRequired>()]);
      await cubit.close();
    });

    test('empty Remote Config value => ForceUpdateNotRequired', () async {
      final deps = _Deps()..required = '';
      final cubit = deps.build();
      final states = await _record(cubit, cubit.start);
      expect(states, [isA<ForceUpdateNotRequired>()]);
      await cubit.close();
    });

    test('waits for waitUntilReady before the first check', () async {
      final ready = Completer<void>();
      final deps = _Deps();
      final cubit = deps.build(waitUntilReady: () => ready.future);
      final startFuture = cubit.start();
      await Future<void>.delayed(Duration.zero);
      expect(deps.currentCalls, 0);
      expect(cubit.state, isA<ForceUpdateInitial>());
      ready.complete();
      await startFuture;
      expect(cubit.state, isA<ForceUpdateRequired>());
      await cubit.close();
    });

    test('waitUntilReady throwing still runs the check (never blocks)',
        () async {
      final deps = _Deps();
      final cubit = deps.build(
          waitUntilReady: () async => throw StateError('rc init failed'));
      final zoneErrors = await _guarded(cubit.start);
      expect(cubit.state, isA<ForceUpdateRequired>());
      expect(zoneErrors.whereType<StateError>(), isEmpty,
          reason: 'the cubit must catch the waitUntilReady error itself');
      await cubit.close();
    });
  });

  group('ForceUpdateCubit.check()', () {
    test('before start() => ignored, no emission, no fetch', () async {
      final deps = _Deps();
      final cubit = deps.build();
      final states = await _record(cubit, () => cubit.check(refresh: true));
      expect(states, isEmpty);
      expect(deps.currentCalls, 0);
      expect(deps.refreshCalls, 0);
      expect(cubit.state, isA<ForceUpdateInitial>());
      await cubit.close();
    });

    test('concurrent check() calls => only one fetch in flight', () async {
      final deps = _Deps()..required = '2.5.1';
      final cubit = deps.build();
      await cubit.start(); // 1 fetch
      expect(deps.currentCalls, 1);

      deps.gateCurrent = Completer<void>();
      final first = cubit.check();
      final second = cubit.check();
      final third = cubit.check(refresh: true);
      await Future<void>.delayed(Duration.zero);
      deps.gateCurrent!.complete();
      await Future.wait([first, second, third]);

      expect(deps.currentCalls, 2,
          reason: 'only the first of the concurrent calls runs');
      expect(deps.refreshCalls, 0,
          reason: 'the ignored refresh call must not hit Remote Config');

      // In-flight flag is released afterwards.
      deps.gateCurrent = null;
      await cubit.check();
      expect(deps.currentCalls, 3);
      await cubit.close();
    });

    test('check(refresh: true) calls refreshRemote before reading versions',
        () async {
      final deps = _Deps();
      final cubit = deps.build();
      await cubit.start();
      deps.callOrder.clear();
      await cubit.check(refresh: true);
      expect(deps.refreshCalls, 1);
      expect(deps.callOrder, ['refresh', 'current', 'required']);
      await cubit.close();
    });

    test('check() without refresh does not call refreshRemote', () async {
      final deps = _Deps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.check();
      expect(deps.refreshCalls, 0);
      await cubit.close();
    });

    test('Required -> NotRequired once Remote Config lowers the minimum',
        () async {
      final deps = _Deps()..required = '2.6.0';
      final cubit = deps.build();
      final states = await _record(cubit, () async {
        await cubit.start();
        deps.required = '2.5.0';
        await cubit.check(refresh: true);
      });
      expect(states,
          [isA<ForceUpdateRequired>(), isA<ForceUpdateNotRequired>()]);
      await cubit.close();
    });

    test('check() after close() is a no-op', () async {
      final deps = _Deps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.close();
      final before = deps.currentCalls;
      await cubit.check();
      expect(deps.currentCalls, before);
    });

    test(
        'requiredVersion throwing => state unchanged, error swallowed, '
        'later checks still run', () async {
      final deps = _Deps()..required = '2.5.1';
      final cubit = deps.build();
      await cubit.start();
      expect(cubit.state, isA<ForceUpdateNotRequired>());

      deps.requiredThrows = StateError('remote config exploded');
      final states = <ForceUpdateState>[];
      final sub = cubit.stream.listen(states.add);
      final zoneErrors = await _guarded(cubit.check);
      await sub.cancel();

      expect(states, isEmpty);
      expect(cubit.state, isA<ForceUpdateNotRequired>());
      expect(zoneErrors.whereType<StateError>(), isEmpty,
          reason: 'the cubit must catch the requiredVersion error itself');

      // _checking was reset in `finally`: a later check works.
      deps.requiredThrows = null;
      deps.required = '3.0.0';
      await cubit.check();
      expect(cubit.state, isA<ForceUpdateRequired>());
      await cubit.close();
    });
  });

  group('ForceUpdateCubit soft update (recommended version)', () {
    _Deps softDeps() => _Deps()
      ..required = ''
      ..recommended = '2.7.0';

    test('recommended > current, no minimum => ForceUpdateRecommended',
        () async {
      final deps = softDeps()..recommended = ' 2.7.0 ';
      final cubit = deps.build();
      await cubit.start();
      expect(
          cubit.state,
          isA<ForceUpdateRecommended>()
              .having((s) => s.recommendedVersion, 'version', '2.7.0'));
      await cubit.close();
    });

    test('recommended <= current => NotRequired', () async {
      final deps = softDeps()..recommended = '2.5.1';
      final cubit = deps.build();
      await cubit.start();
      expect(cubit.state, isA<ForceUpdateNotRequired>());
      await cubit.close();
    });

    test('minimum takes priority over recommended', () async {
      final deps = softDeps()..required = '2.6.0';
      final cubit = deps.build();
      await cubit.start();
      expect(
          cubit.state,
          isA<ForceUpdateRequired>()
              .having((s) => s.requiredVersion, 'version', '2.6.0'));
      await cubit.close();
    });

    test('invalid recommended value never prompts', () async {
      final deps = softDeps()..recommended = '2.7.0+202x';
      final cubit = deps.build();
      await cubit.start();
      expect(cubit.state, isA<ForceUpdateRecommended>(),
          reason: 'build suffix is ignored: 2.7.0 > 2.5.1');
      deps.recommended = 'abc';
      await cubit.check();
      expect(cubit.state, isA<ForceUpdateNotRequired>());
      await cubit.close();
    });

    test('snoozeRecommended => NotRequired and persists version + time',
        () async {
      final deps = softDeps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();
      expect(cubit.state, isA<ForceUpdateNotRequired>());
      expect(deps.snoozeWrites, 1);
      expect(deps.snooze!.version, '2.7.0');
      expect(deps.snooze!.at, deps.now);
      await cubit.close();
    });

    test('snoozed version stays hidden until remindAfter has passed',
        () async {
      final deps = softDeps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();

      deps.now = deps.now.add(const Duration(hours: 71, minutes: 59));
      await cubit.check(refresh: true);
      expect(cubit.state, isA<ForceUpdateNotRequired>());

      deps.now = deps.now.add(const Duration(minutes: 1)); // exactly 72h
      await cubit.check(refresh: true);
      expect(cubit.state, isA<ForceUpdateRecommended>());
      await cubit.close();
    });

    test('a newer recommended version re-prompts immediately', () async {
      final deps = softDeps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();

      deps.recommended = '2.8.0';
      await cubit.check(refresh: true);
      expect(
          cubit.state,
          isA<ForceUpdateRecommended>()
              .having((s) => s.recommendedVersion, 'version', '2.8.0'));
      await cubit.close();
    });

    test('snooze does not suppress the mandatory popup', () async {
      final deps = softDeps();
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();

      deps.required = '2.7.0';
      await cubit.check(refresh: true);
      expect(cubit.state, isA<ForceUpdateRequired>());
      await cubit.close();
    });

    test('remindAfter = 0 => re-prompts on the next check', () async {
      final deps = softDeps()..remindAfter = Duration.zero;
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();
      await cubit.check();
      expect(cubit.state, isA<ForceUpdateRecommended>());
      await cubit.close();
    });

    test('clock moved back before the snooze time => snooze expired',
        () async {
      final deps = softDeps()
        ..snooze = SoftUpdateSnooze(
            version: '2.7.0', at: DateTime(2027, 1, 1)); // in the "future"
      final cubit = deps.build();
      await cubit.start();
      expect(cubit.state, isA<ForceUpdateRecommended>());
      await cubit.close();
    });

    test('snoozeRecommended is a no-op unless the soft prompt is showing',
        () async {
      final deps = _Deps(); // required 2.6.0 => hard popup
      final cubit = deps.build();
      await cubit.start();
      await cubit.snoozeRecommended();
      expect(cubit.state, isA<ForceUpdateRequired>());
      expect(deps.snoozeWrites, 0);
      await cubit.close();
    });

    test('writeSnooze failing still hides the prompt', () async {
      final deps = softDeps();
      final cubit = ForceUpdateCubit(
        currentVersion: () async => deps.current,
        minimumVersion: () => deps.required,
        recommendedVersion: () => deps.recommended,
        writeSnooze: (_) async => throw StateError('prefs down'),
      );
      final zoneErrors = await _guarded(() async {
        await cubit.start();
        await cubit.snoozeRecommended();
      });
      expect(cubit.state, isA<ForceUpdateNotRequired>());
      expect(zoneErrors.whereType<StateError>(), isEmpty);
      await cubit.close();
    });
  });
}
