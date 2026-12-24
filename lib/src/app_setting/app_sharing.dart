import 'package:flutter/material.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:share_plus/share_plus.dart';

/// A share-sheet anchor iOS always accepts.
///
/// On iPad the share sheet is a popover, and share_plus throws
/// `PlatformException(sharePositionOrigin)` when the rect is empty or not
/// fully inside the presenting view. The caller's whole widget box often is
/// neither: it can be scrolled partly off screen, have no size yet, or belong
/// to a context that was unmounted during an await.
///
/// Returns the caller's box clipped to the screen when that is not empty,
/// otherwise a small rect at the centre of the screen.
Rect shareOriginOf(BuildContext context) {
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final view = dispatcher.implicitView ??
      (dispatcher.views.isEmpty ? null : dispatcher.views.first);
  final screen = view == null
      ? Rect.zero
      : Offset.zero & (view.physicalSize / view.devicePixelRatio);

  if (context.mounted) {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.attached &&
        renderObject.hasSize) {
      final box = renderObject.localToGlobal(Offset.zero) & renderObject.size;
      final visible = box.intersect(screen);
      if (visible.width > 0 && visible.height > 0) return visible;
    }
  }
  return Rect.fromCenter(center: screen.center, width: 1, height: 1);
}

class AppShare {
  AppShare._privateConstructor();
  static final AppShare instance = AppShare._privateConstructor();

  /// Opens the share sheet. A failure (rejected anchor, no share target) is
  /// recorded as non-fatal: there is nothing else for the user to do.
  Future<void> _share(BuildContext context, String text, String subject) async {
    try {
      await Share.share(
        text,
        subject: subject,
        sharePositionOrigin: shareOriginOf(context),
      );
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }
  }

  Future<void> userReferralCode(BuildContext context, String _shareLink) =>
      _share(
        context,
        'Ứng dụng DiaB giúp bạn cải thiện sức khỏe bằng cách đơn giản hóa việc theo dõi chỉ số đường huyết, kết nối tư vấn cùng bác sĩ và thỏa thích lướt xem video hướng dẫn kiểm soát đường huyết hiệu quả. Nhấp vào hình ảnh bên dưới để tải ứng dụng ngay!\n$_shareLink',
        'DIAB | Ứng dụng giúp quản lý đường huyết hiệu quả',
      );

  Future<void> lessonDetail(
      BuildContext context, String _shareLink, String lessonName) {
    final user = AppSettings.userInfo!;
    return _share(
      context,
      '${user.fullName} đã chia sẻ cho bạn bài học $lessonName từ ứng dụng DiaB - ứng dụng tự quản lý bệnh đái tháo đường và kết nối với chuyên gia.\n$_shareLink',
      'DIAB | Ứng dụng giúp quản lý đường huyết hiệu quả',
    );
  }

  Future<void> shareNews(BuildContext context, String _shareLink) => _share(
        context,
        'DiaB hướng dẫn chế độ dinh dưỡng, vận động, nghỉ ngơi cho người đái tháo đường\n$_shareLink',
        'DIAB | Ứng dụng giúp quản lý đường huyết hiệu quả',
      );
}
