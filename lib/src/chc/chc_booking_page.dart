import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/chc/chc_link_parser.dart';
import 'package:medical/src/widgets/app_bar_widget.dart';
import 'package:url_launcher/url_launcher.dart';

/// Luồng đặt/đổi lịch CHC (T-332): hiển thị web-view đặt lịch (Mobile view)
/// trong app, token đi theo URL. Dùng InAppWebView như màn Cửa hàng.
class ChcBookingPage extends StatefulWidget {
  const ChcBookingPage({Key? key, required this.link, required this.parser})
      : super(key: key);

  final ChcLink link;
  final ChcLinkParser parser;

  @override
  State<ChcBookingPage> createState() => _ChcBookingPageState();
}

class _ChcBookingPageState extends State<ChcBookingPage> {
  InAppWebViewController? _controller;
  bool _loading = true;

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
                    URLRequest(url: WebUri.uri(widget.link.webUri)),
                initialSettings: InAppWebViewSettings(
                  // Không lưu cookie/cache: token chỉ sống trong phiên màn này.
                  incognito: true,
                  useShouldOverrideUrlLoading: true,
                  javaScriptEnabled: true,
                  mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                ),
                onWebViewCreated: (c) => _controller = c,
                onLoadStart: (_, __) => setState(() => _loading = true),
                onLoadStop: (_, __) => setState(() => _loading = false),
                onReceivedError: (_, __, ___) =>
                    setState(() => _loading = false),
                shouldOverrideUrlLoading: (controller, action) async {
                  final target = action.request.url;
                  final uri = target == null ? null : Uri.tryParse('$target');
                  switch (widget.parser.decideNavigation(uri)) {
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
                  if (widget.parser.decideNavigation(uri) ==
                      ChcNavDecision.external) {
                    await _openExternal(uri);
                  }
                  return false;
                },
              ),
            ),
            if (_loading) const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
