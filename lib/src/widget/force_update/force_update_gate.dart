import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:store_redirect/store_redirect.dart';

import 'force_update_cubit.dart';

/// App-wide update gate. Mounted in `MaterialApp.builder` (above the
/// Navigator), it shows one of two popups as an overlay:
///
/// - **Required** (below `MIN_*_STORE_VERSION`): covers every route (splash,
///   login, tabbar, deep-linked pages), can't be removed by route changes and
///   has no dismiss action — tapping "Cập nhật" opens the store and the popup
///   stays until a re-check (on resume) finds the app up to date.
///   Android system back still reaches the Navigator underneath, but the gate
///   stays on top, so the app remains unusable.
/// - **Recommended** (below `*_STORE_VERSION`): "Để sau" / "Cập nhật", both
///   snooze it for `SOFT_UPDATE_REMIND_HOURS`. Only shown while
///   [softPromptAllowed] is true — the main tab screen sets it, so the prompt
///   never interrupts splash, login or a flow the user is in the middle of.
class ForceUpdateGate extends StatefulWidget {
  const ForceUpdateGate({
    super.key,
    required this.child,
    this.cubit,
    this.enabled = Const.ENVIRONMENT_DEFAULT == 'product',
  });

  final Widget child;

  /// Injectable for tests; defaults to [ForceUpdateCubit.platform].
  final ForceUpdateCubit? cubit;
  final bool enabled;

  /// True while the main tab screen is the visible route (see TabbarController).
  static final ValueNotifier<bool> softPromptAllowed = ValueNotifier(false);

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate>
    with WidgetsBindingObserver {
  late final ForceUpdateCubit _cubit =
      widget.cubit ?? ForceUpdateCubit.platform();

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      WidgetsBinding.instance.addObserver(this);
      _cubit.start();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _cubit.check(refresh: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.cubit == null) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ForceUpdateGate.softPromptAllowed,
      builder: (context, softAllowed, _) =>
          BlocBuilder<ForceUpdateCubit, ForceUpdateState>(
        bloc: _cubit,
        builder: (context, state) {
          final Widget? popup = switch (state) {
            ForceUpdateRequired(:final requiredVersion) =>
              _UpdatePopup.required(version: requiredVersion),
            ForceUpdateRecommended(:final recommendedVersion)
                when softAllowed =>
              _UpdatePopup.recommended(
                version: recommendedVersion,
                onSnooze: _cubit.snoozeRecommended,
              ),
            _ => null,
          };
          if (popup == null) return widget.child;
          return Stack(
            children: [
              // Keep the app mounted (state preserved) but unreachable.
              ExcludeFocus(child: widget.child),
              Positioned.fill(child: popup),
            ],
          );
        },
      ),
    );
  }
}

class _UpdatePopup extends StatelessWidget {
  const _UpdatePopup.required({required this.version}) : onSnooze = null;

  const _UpdatePopup.recommended({
    required this.version,
    required VoidCallback this.onSnooze,
  });

  final String version;

  /// Null => mandatory popup (no "Để sau").
  final VoidCallback? onSnooze;

  Future<void> _openStore() async {
    try {
      final packageName = (await PackageInfo.fromPlatform()).packageName;
      await StoreRedirect.redirect(
        androidAppId: packageName,
        iOSAppId: Const.IOS_APP_STORE_ID,
      );
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onSnooze = this.onSnooze;
    final message = onSnooze == null
        ? R.string.mes_force_update_required.tr(args: [version])
        : R.string.mes_new_version_available.tr(args: [version]);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          ModalBarrier(
            dismissible: false,
            color: R.color.color0xff003F38.withValues(alpha: 0.5),
          ),
          Center(
            child: CupertinoAlertDialog(
              title: Text(R.string.cap_nhat.tr()),
              content: Text(message, textAlign: TextAlign.center),
              actions: <Widget>[
                if (onSnooze != null)
                  CupertinoDialogAction(
                    onPressed: onSnooze,
                    child: Text(R.string.later.tr()),
                  ),
                CupertinoDialogAction(
                  isDefaultAction: true,
                  onPressed: () {
                    // Soft prompt: snooze too, so returning from the store
                    // without updating doesn't re-show it right away.
                    onSnooze?.call();
                    _openStore();
                  },
                  child: Text(R.string.cap_nhat.tr()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
