import 'package:flutter/widgets.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';

/// Jumps a [PageController], waiting for its PageView when needed.
///
/// `PageController.jumpToPage` throws when no PageView is attached yet
/// ("Bad state: No element" in release). Deep links and observer
/// notifications can ask the tab bar to switch tabs before its first frame,
/// so a jump requested then is kept and applied right after that frame.
/// Only the latest request counts, and only one frame callback is scheduled.
class PageJumper {
  PageJumper(this.controller, {required this.isMounted, required this.onJumped});

  final PageController controller;
  final bool Function() isMounted;

  /// Called after each jump. [deferred] is true when the jump waited for the
  /// PageView to be attached.
  final void Function(int index, {required bool deferred}) onJumped;

  int? _pending;

  void jumpTo(int index) {
    if (controller.hasClients) {
      _pending = null;
      controller.jumpToPage(index);
      onJumped(index, deferred: false);
      return;
    }
    final alreadyScheduled = _pending != null;
    _pending = index;
    if (alreadyScheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyPending());
  }

  void _applyPending() {
    final target = _pending;
    _pending = null;
    if (target == null || !isMounted()) return;
    if (!controller.hasClients) {
      // The PageView is still not in the tree one frame later; there is no
      // page to show. Record it rather than retry on every frame.
      TrackingManager.recordError(
        StateError('PageView not attached; jump to page $target dropped'),
        StackTrace.current,
      );
      return;
    }
    controller.jumpToPage(target);
    onJumped(target, deferred: true);
  }
}
