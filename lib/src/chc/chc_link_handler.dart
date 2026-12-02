import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:medical/src/chc/chc_link_parser.dart';

/// Nhận link CHC (Android App Links / iOS Universal Links qua app_links),
/// mở màn đặt lịch CHC (WebView). Token chỉ giữ trong bộ nhớ, không log.
class ChcLinkHandler {
  ChcLinkHandler._();
  static final ChcLinkHandler instance = ChcLinkHandler._();

  /// Test có thể thay parser.
  @visibleForTesting
  ChcLinkParser? parserOverride;

  /// Do app nối vào (flash_screen): app đã sẵn sàng điều hướng chưa, và mở
  /// màn CHC. Tách ra để handler không phụ thuộc navigatorKey/AppSettings.
  bool Function() isReady = () => false;
  void Function(ChcLink link) open = (_) {};

  ChcLinkParser get _parser => parserOverride ?? ChcLinkParser.fromConfig();

  Duration settleDelay = const Duration(milliseconds: 600);

  /// Chu kỳ kiểm tra app đã sẵn sàng và thời gian chờ tối đa (khởi động chậm,
  /// mạng yếu...). Hết hạn mới bỏ link, tránh rơi link âm thầm.
  @visibleForTesting
  Duration pollInterval = const Duration(milliseconds: 200);
  @visibleForTesting
  Duration maxWait = const Duration(minutes: 10);

  /// Số màn CHC đang mở (do ChcBookingPage đăng ký) để không chồng màn.
  int openPages = 0;
  bool get isPageOpen => openPages > 0;

  bool _waiting = false;
  StreamSubscription<Uri>? _sub;
  ChcLink? _pending;
  String? _lastToken;
  DateTime? _lastOpenedAt;

  /// Link nhận khi cold start đang chờ app sẵn sàng.
  bool get hasPending => _pending != null;

  /// Lắng nghe link khi app đang chạy (foreground/nền). Gọi 1 lần.
  void start() {
    if (_sub != null || _parser.hosts.isEmpty) return;
    _sub = AppLinks().uriLinkStream.listen(
          (uri) => handleUri(uri),
          onError: (_) {},
        );
  }

  /// Chỉ kiểm tra [uri] có phải link CHC không (không mở, không xếp hàng).
  /// Dùng cho các listener deeplink khác để bỏ qua link CHC, vì
  /// [start] đã tự xử lý link CHC từ cùng stream.
  bool isChcLink(Uri? uri) => _parser.parse(uri) != null;

  /// true nếu [uri] là link CHC (đã mở hoặc xếp hàng chờ) để caller bỏ qua
  /// các handler deeplink khác. [coldStart]=true: chỉ lưu chờ, mở sau splash.
  bool handleUri(Uri? uri, {bool coldStart = false}) {
    final link = _parser.parse(uri);
    if (link == null) return false;
    if (coldStart || !isReady()) {
      _pending = link;
      // Link tới lúc chưa sẵn sàng (splash chậm, nền): tự mở khi sẵn sàng.
      if (!coldStart) openPendingWhenReady();
    } else {
      _open(link);
    }
    return true;
  }

  /// Mở link đang chờ (cold start) sau khi splash điều hướng xong.
  Future<void> openPendingWhenReady() async {
    if (_waiting) return;
    _waiting = true;
    try {
      final deadline = DateTime.now().add(maxWait);
      while (_pending != null && DateTime.now().isBefore(deadline)) {
        if (isReady()) {
          // Chờ route đầu (tabbar/step_list) dựng xong để back quay về đúng.
          await Future<void>.delayed(settleDelay);
          final link = _pending;
          _pending = null;
          if (link != null) _open(link);
          return;
        }
        await Future<void>.delayed(pollInterval);
      }
      _pending = null;
    } finally {
      _waiting = false;
    }
  }

  void _open(ChcLink link) {
    // Chặn mở trùng (link đầu vừa vào stream lẫn getInitialLink).
    final now = DateTime.now();
    if (_lastToken == link.token &&
        _lastOpenedAt != null &&
        now.difference(_lastOpenedAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastToken = link.token;
    _lastOpenedAt = now;
    open(link);
  }

  @visibleForTesting
  void resetForTest() {
    _pending = null;
    _lastToken = null;
    _lastOpenedAt = null;
    parserOverride = null;
    isReady = () => false;
    open = (_) {};
    settleDelay = const Duration(milliseconds: 600);
    pollInterval = const Duration(milliseconds: 200);
    maxWait = const Duration(minutes: 10);
    openPages = 0;
    _waiting = false;
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
