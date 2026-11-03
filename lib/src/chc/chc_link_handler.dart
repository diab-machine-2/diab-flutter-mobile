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

  @visibleForTesting
  Duration settleDelay = const Duration(milliseconds: 600);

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

  /// true nếu [uri] là link CHC (đã mở hoặc xếp hàng chờ) để caller bỏ qua
  /// các handler deeplink khác. [coldStart]=true: chỉ lưu chờ, mở sau splash.
  bool handleUri(Uri? uri, {bool coldStart = false}) {
    final link = _parser.parse(uri);
    if (link == null) return false;
    if (coldStart || !isReady()) {
      _pending = link;
    } else {
      _open(link);
    }
    return true;
  }

  /// Mở link đang chờ (cold start) sau khi splash điều hướng xong.
  Future<void> openPendingWhenReady() async {
    for (var i = 0; i < 50 && _pending != null; i++) {
      if (isReady()) {
        // Chờ route đầu (tabbar/step_list) dựng xong để back quay về đúng.
        await Future<void>.delayed(settleDelay);
        final link = _pending;
        _pending = null;
        if (link != null) _open(link);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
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
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
