import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/app_setting/firebase_remote_config.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/utils/version_utils.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:package_info_plus/package_info_plus.dart';

part 'force_update_state.dart';

/// When the user last dismissed the soft prompt, and for which version.
class SoftUpdateSnooze {
  const SoftUpdateSnooze({required this.version, required this.at});

  final String version;
  final DateTime at;
}

/// Decides which update prompt (if any) the installed app needs, from Remote
/// Config:
/// - below `MIN_PLAY_STORE_VERSION` / `MIN_APP_STORE_VERSION` =>
///   [ForceUpdateRequired] (blocking);
/// - else below `PLAY_STORE_VERSION` / `APP_STORE_VERSION` =>
///   [ForceUpdateRecommended] (dismissible), unless the user snoozed that same
///   version less than `SOFT_UPDATE_REMIND_HOURS` ago.
///
/// Dependencies are injected as functions so the cubit can be unit-tested
/// without Firebase / platform channels — see [ForceUpdateCubit.platform] for
/// the real wiring.
class ForceUpdateCubit extends Cubit<ForceUpdateState> {
  ForceUpdateCubit({
    required Future<String?> Function() currentVersion,
    required String? Function() minimumVersion,
    String? Function()? recommendedVersion,
    Duration Function()? remindAfter,
    SoftUpdateSnooze? Function()? readSnooze,
    Future<void> Function(SoftUpdateSnooze snooze)? writeSnooze,
    DateTime Function()? now,
    Future<void> Function()? waitUntilReady,
    Future<void> Function()? refreshRemote,
  })  : _currentVersion = currentVersion,
        _minimumVersion = minimumVersion,
        _recommendedVersion = recommendedVersion,
        _remindAfter = remindAfter,
        _readSnooze = readSnooze,
        _writeSnooze = writeSnooze,
        _now = now ?? DateTime.now,
        _waitUntilReady = waitUntilReady,
        _refreshRemote = refreshRemote,
        super(const ForceUpdateInitial());

  static const String _snoozeVersionKey = 'soft_update_snoozed_version';
  static const String _snoozeAtKey = 'soft_update_snoozed_at_ms';

  /// Production wiring: installed version from `PackageInfo`, versions from
  /// Remote Config for the current platform, snooze in SharedPreferences.
  factory ForceUpdateCubit.platform() {
    final rc = FirebaseRemoteSetting.instance;
    return ForceUpdateCubit(
      currentVersion: () async => (await PackageInfo.fromPlatform()).version,
      minimumVersion: () {
        if (Platform.isAndroid) return rc.minPlayStoreVersion;
        if (Platform.isIOS) return rc.minAppStoreVersion;
        return null;
      },
      recommendedVersion: () {
        if (Platform.isAndroid) return rc.playStoreVersion;
        if (Platform.isIOS) return rc.appStoreVersion;
        return null;
      },
      remindAfter: () => Duration(hours: rc.softUpdateRemindHours),
      readSnooze: () {
        final version = appPreference.getData(_snoozeVersionKey);
        final atMs = appPreference.getIntData(_snoozeAtKey);
        if (version == null || atMs == null) return null;
        return SoftUpdateSnooze(
          version: version,
          at: DateTime.fromMillisecondsSinceEpoch(atMs),
        );
      },
      writeSnooze: (snooze) async {
        await appPreference.setData(_snoozeVersionKey, snooze.version);
        await appPreference.setData(
            _snoozeAtKey, snooze.at.millisecondsSinceEpoch);
      },
      waitUntilReady: () => rc.initialized,
      refreshRemote: () => rc.refreshStoreVersions(),
    );
  }

  final Future<String?> Function() _currentVersion;
  final String? Function() _minimumVersion;
  final String? Function()? _recommendedVersion;
  final Duration Function()? _remindAfter;
  final SoftUpdateSnooze? Function()? _readSnooze;
  final Future<void> Function(SoftUpdateSnooze snooze)? _writeSnooze;
  final DateTime Function() _now;
  final Future<void> Function()? _waitUntilReady;
  final Future<void> Function()? _refreshRemote;

  bool _ready = false;
  bool _checking = false;

  /// Cold-start check: waits for Remote Config to be initialised, then checks.
  Future<void> start() async {
    try {
      await _waitUntilReady?.call();
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }
    _ready = true;
    await check();
  }

  /// Re-evaluates the requirement. With [refresh], re-fetches Remote Config
  /// first (used on app resume). Ignored until [start] has finished waiting
  /// for Remote Config, and while another check is in flight.
  Future<void> check({bool refresh = false}) async {
    if (!_ready || _checking || isClosed) return;
    _checking = true;
    try {
      if (refresh) await _refreshRemote?.call();
      final current = await _currentVersion();
      final minimum = _minimumVersion();
      if (isClosed) return;
      if (isUpdateRequired(currentVersion: current, requiredVersion: minimum)) {
        emit(ForceUpdateRequired(minimum!.trim()));
        return;
      }
      final recommended = _recommendedVersion?.call();
      if (isUpdateRequired(
              currentVersion: current, requiredVersion: recommended) &&
          !_isSnoozed(recommended!.trim())) {
        emit(ForceUpdateRecommended(recommended.trim()));
      } else {
        emit(const ForceUpdateNotRequired());
      }
    } catch (e, s) {
      // Never block the user because of a failing check.
      TrackingManager.recordError(e, s);
    } finally {
      _checking = false;
    }
  }

  /// "Để sau" (or "Cập nhật") on the soft prompt: hides it and snoozes this
  /// version for `SOFT_UPDATE_REMIND_HOURS`. A newer version re-prompts
  /// immediately. No-op unless the soft prompt is showing.
  Future<void> snoozeRecommended() async {
    final state = this.state;
    if (state is! ForceUpdateRecommended || isClosed) return;
    emit(const ForceUpdateNotRequired());
    try {
      await _writeSnooze?.call(
          SoftUpdateSnooze(version: state.recommendedVersion, at: _now()));
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }
  }

  bool _isSnoozed(String version) {
    final snooze = _readSnooze?.call();
    if (snooze == null || snooze.version.trim() != version) return false;
    final elapsed = _now().difference(snooze.at);
    // A negative elapsed time (device clock moved back) counts as expired, so
    // a clock change can't hide the prompt indefinitely.
    if (elapsed.isNegative) return false;
    return elapsed < (_remindAfter?.call() ?? Duration.zero);
  }
}
