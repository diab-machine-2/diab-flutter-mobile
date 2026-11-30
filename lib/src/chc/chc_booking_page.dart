import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/chc/chc_link_handler.dart';
import 'package:medical/src/chc/chc_link_parser.dart';
import 'package:medical/src/widgets/app_bar_widget.dart';
import 'package:url_launcher/url_launcher.dart';

/// Luồng đặt/đổi lịch CHC (T-332): hiển thị web-view đặt lịch (Mobile view)
/// trong app, token đi theo URL. Dùng InAppWebView như màn Cửa hàng.
class ChcBookingPage extends StatefulWidget {
  const ChcBookingPage({Key? key, required ChcLink this.link, required this.parser})
      : super(key: key);

  /// Mở route không kèm link hợp lệ: chỉ hiện trang trống có nút back.
  const ChcBookingPage.invalid({Key? key})
      : link = null,
        parser = null,
        super(key: key);

  final ChcLink? link;
  final ChcLinkParser? parser;

  @override
  State<ChcBookingPage> createState() => _ChcBookingPageState();
}

class _ChcBookingPageState extends State<ChcBookingPage> {
  InAppWebViewController? _controller;
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    ChcLinkHandler.instance.openPages++;
  }

  @override
  void dispose() {
    ChcLinkHandler.instance.openPages--;
    super.dispose();
  }

  /// Back trên header và nút back hệ thống: lùi trang trong web-view trước,
  /// hết lịch sử thì đóng màn.
  Future<void> _back() async {
    final c = _controller;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openExternal(Uri? target) async {
    if (target == null) return;
    try {
      await launchUrl(target, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final parser = widget.parser;
    if (link == null || parser == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBarWidget(title: R.string.chc_booking_title.tr()),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBarWidget(
          title: R.string.chc_booking_title.tr(),
          onBack: _back,
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: InAppWebView(
                initialUrlRequest:
                    URLRequest(url: WebUri.uri(link.webUri)),
                initialSettings: InAppWebViewSettings(
                  // Không lưu cookie/cache: token chỉ sống trong phiên màn này.
                  incognito: true,
                  useShouldOverrideUrlLoading: true,
                  javaScriptEnabled: true,
                  mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                ),
                onWebViewCreated: (c) => _controller = c,
                onLoadStart: (_, __) => setState(() {
                  _loading = true;
                  _error = false;
                }),
                onLoadStop: (_, __) => setState(() => _loading = false),
                // Trang chính không tải được (mất mạng, DNS, TLS...): hiện lỗi + Thử lại.
                onReceivedError: (_, request, __) => setState(() {
                  _loading = false;
                  if (request.isForMainFrame ?? true) _error = true;
                }),
                onReceivedHttpError: (_, request, response) {
                  if ((request.isForMainFrame ?? false) &&
                      (response.statusCode ?? 0) >= 400) {
                    setState(() {
                      _loading = false;
                      _error = true;
                    });
                  }
                },
                shouldOverrideUrlLoading: (controller, action) async {
                  final target = action.request.url;
                  final uri = target == null ? null : Uri.tryParse('$target');
                  switch (parser.decideNavigation(uri)) {
                    case ChcNavDecision.internal:
                      return NavigationActionPolicy.ALLOW;
                    case ChcNavDecision.external:
                      // Zalo OA, Google Maps, tel, mailto... mở ngoài app.
                      await _openExternal(uri);
                      return NavigationActionPolicy.CANCEL;
                    case ChcNavDecision.block:
                      return NavigationActionPolicy.CANCEL;
                  }
                },
                // window.open / target=_blank (thường là Zalo OA, Maps)
                onCreateWindow: (controller, action) async {
                  final target = action.request.url;
                  final uri = target == null ? null : Uri.tryParse('$target');
                  if (parser.decideNavigation(uri) ==
                      ChcNavDecision.external) {
                    await _openExternal(uri);
                  }
                  return false;
                },
              ),
            ),
            if (_error)
              Positioned.fill(
                child: Container(
                  color: Colors.white,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(R.string.chc_load_error.tr(),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _error = false);
                          _controller?.reload();
                        },
                        child: Text(R.string.retry.tr()),
                      ),
                    ],
                  ),
                ),
              ),
            if (_loading && !_error) const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
