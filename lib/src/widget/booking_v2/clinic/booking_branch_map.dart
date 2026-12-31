import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/common/booking_support_sheet.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:url_launcher/url_launcher.dart';

const double _mapHeight = 140;

/// Without an answer from the map page by then, the map counts as failed.
const Duration _mapTimeout = Duration(seconds: 15);

/// The app's site: Google Maps only draws inside a page of a real origin.
const String _mapPageOrigin = 'https://diab.com.vn';

Future<bool> _launch(Uri uri, LaunchMode mode) => launchUrl(uri, mode: mode);

/// Google's embedded map with its marker on [branch] (drawn a few seconds
/// after the map). Needs no API key and costs nothing.
@visibleForTesting
Uri bookingMapEmbedUri(BookingBranch branch, String language) =>
    Uri.https('www.google.com', '/maps', {
      'q': '${branch.latitude},${branch.longitude}',
      'z': '16',
      'hl': language,
      'output': 'embed',
    });

typedef BookingMapViewBuilder = Widget Function(
  Uri uri, {
  required VoidCallback onReady,
  required VoidCallback onFailed,
});

/// Builds the web view of [bookingMapEmbedUri]. Tests swap it: they have no
/// web view.
@visibleForTesting
BookingMapViewBuilder bookingMapView = _mapWebView;

Widget _mapWebView(
  Uri uri, {
  required VoidCallback onReady,
  required VoidCallback onFailed,
}) =>
    InAppWebView(
      initialData: InAppWebViewInitialData(
        data: _mapPage(uri),
        baseUrl: WebUri(_mapPageOrigin),
      ),
      initialSettings: InAppWebViewSettings(
        transparentBackground: true,
        supportZoom: false,
        disableHorizontalScroll: true,
        disableVerticalScroll: true,
      ),
      onWebViewCreated: (controller) => controller.addJavaScriptHandler(
        handlerName: 'mapReady',
        callback: (_) => onReady(),
      ),
      onReceivedError: (_, request, __) {
        // Only the map itself: a missing icon or tile is not a failed map.
        if (request.url.path.startsWith('/maps')) onFailed();
      },
    );

/// Google refuses to draw the embedded map outside an iframe.
String _mapPage(Uri uri) => '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<style>
  html, body { margin: 0; height: 100%; overflow: hidden; }
  iframe { border: 0; width: 100%; height: 100%; display: block; }
</style>
</head>
<body>
<script>
  var loaded = false, bridge = false;
  function tell() {
    if (loaded && bridge) window.flutter_inappwebview.callHandler('mapReady');
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', function () {
    bridge = true;
    tell();
  });
</script>
<iframe src="${const HtmlEscape().convert(uri.toString())}" onload="loaded = true; tell()"></iframe>
</body>
</html>
''';

/// HF2b: the map inside the selected branch row.
/// View only: just the "Chỉ đường" pill reacts, it opens
/// [showBookingMapAppsSheet]; there is no in-app route. A failed map (2e)
/// keeps the pill and never blocks picking the branch. A branch without
/// coordinates shows nothing.
class BookingBranchMap extends StatelessWidget {
  const BookingBranchMap({super.key, required this.branch, this.launcher});

  final BookingBranch branch;
  final BookingLinkLauncher? launcher;

  @override
  Widget build(BuildContext context) {
    if (!branch.hasLocation) return const SizedBox.shrink();
    final uri = bookingMapEmbedUri(branch, context.locale.languageCode);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: _mapHeight,
        child: _EmbeddedMap(
          key: ValueKey(uri),
          uri: uri,
          onDirections: () => showBookingMapAppsSheet(context,
              branch: branch, launcher: launcher),
        ),
      ),
    );
  }
}

class _EmbeddedMap extends StatefulWidget {
  const _EmbeddedMap({
    super.key,
    required this.uri,
    required this.onDirections,
  });

  final Uri uri;
  final VoidCallback onDirections;

  @override
  State<_EmbeddedMap> createState() => _EmbeddedMapState();
}

class _EmbeddedMapState extends State<_EmbeddedMap> {
  int _attempt = 0;
  bool _ready = false;
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() => _timer = Timer(_mapTimeout, _onFailed);

  void _onReady() {
    if (!mounted || _failed) return;
    _timer?.cancel();
    setState(() => _ready = true);
  }

  // Also after _onReady: the iframe reports "loaded" for an error page too.
  void _onFailed() {
    if (!mounted || _failed) return;
    _timer?.cancel();
    setState(() => _failed = true);
  }

  void _retry() {
    setState(() {
      _attempt++;
      _ready = _failed = false;
    });
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _MapErrorBox(onRetry: _retry, onDirections: widget.onDirections);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: IgnorePointer(
            child: KeyedSubtree(
              key: ValueKey(_attempt),
              child: bookingMapView(widget.uri,
                  onReady: _onReady, onFailed: _onFailed),
            ),
          ),
        ),
        if (!_ready) const BookingSkeleton(height: _mapHeight, radius: 12),
        Positioned(
          right: 10,
          // Above Google's copyright line, which has to stay readable.
          bottom: 10,
          child: _DirectionsPill(onTap: widget.onDirections),
        ),
      ],
    );
  }
}

/// 2e: the map did not load. The branch list and the way there keep working.
class _MapErrorBox extends StatelessWidget {
  const _MapErrorBox({required this.onRetry, required this.onDirections});

  final VoidCallback onRetry;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: R.color.neutralBg1,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 24, color: R.color.grey),
            const SizedBox(height: 6),
            Text(
              R.string.booking_map_error.tr(),
              textAlign: TextAlign.center,
              style: R.style.normalTextStyle.neutral3,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Pill(
                  label: R.string.retry.tr(),
                  onTap: onRetry,
                  outlined: true,
                ),
                const SizedBox(width: 8),
                _DirectionsPill(onTap: onDirections, outlined: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectionsPill extends StatelessWidget {
  const _DirectionsPill({required this.onTap, this.outlined = false});

  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) => _Pill(
        label: R.string.booking_directions.tr(),
        icon: Icons.near_me_outlined,
        onTap: onTap,
        outlined: outlined,
      );
}

/// Small white pill: outlined on grey, shadowed on the map picture.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onTap,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(
      side: outlined
          ? BorderSide(color: R.color.color0xffDADEDF)
          : BorderSide.none,
    );
    // Drawn 32 high as in Figma; the touch area is 48 (a11y).
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      excludeFromSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Semantics(
          button: true,
          child: Material(
            color: R.color.white,
            shape: shape,
            elevation: outlined ? 0 : 2,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 16, color: R.color.accentColor),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label,
                        maxLines: 1,
                        style: R.style.boldSmallStyle
                            .copyWith(color: R.color.accentColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 2b: lets the patient pick the app that draws the route to [branch].
/// Google Maps always; Apple Maps only on iOS ([platform] defaults to
/// [defaultTargetPlatform]). Closes after a successful launch; a failed one
/// shows a toast and keeps the sheet.
Future<void> showBookingMapAppsSheet(
  BuildContext context, {
  required BookingBranch branch,
  BookingLinkLauncher? launcher,
  TargetPlatform? platform,
}) async {
  if (!branch.hasLocation) return;
  await showModalBottomSheet<void>(
    context: context,
    // The flow runs in a nested Navigator: cover its header too.
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: R.color.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _BookingMapAppsSheet(
      branch: branch,
      launcher: launcher ?? _launch,
      showApple: (platform ?? defaultTargetPlatform) == TargetPlatform.iOS,
    ),
  );
}

Uri _googleDirections(BookingBranch branch) =>
    Uri.parse('https://www.google.com/maps/dir/?api=1'
        '&destination=${branch.latitude},${branch.longitude}');

Uri _appleDirections(BookingBranch branch) => Uri.parse(
    'https://maps.apple.com/?daddr=${branch.latitude},${branch.longitude}'
    '&q=${Uri.encodeComponent(branch.name?.trim() ?? '')}');

class _BookingMapAppsSheet extends StatelessWidget {
  const _BookingMapAppsSheet({
    required this.branch,
    required this.launcher,
    required this.showApple,
  });

  final BookingBranch branch;
  final BookingLinkLauncher launcher;
  final bool showApple;

  Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await launcher(uri, LaunchMode.externalApplication);
    } catch (_) {
      // No app handles the link: same message as a refusal.
    }
    if (!context.mounted) return;
    if (opened) {
      Navigator.of(context).pop();
      return;
    }
    Message.showToastMessage(context, R.string.booking_map_open_failed.tr());
    // The toast waits for the next frame, and an idle sheet draws none.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final name = branch.name?.trim() ?? '';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: R.color.color0xffDADEDF,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              R.string.booking_map_apps.tr(),
              style:
                  R.style.boldXLargeStyle.copyWith(color: R.color.accentColor),
            ),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(name, style: R.style.normalTextStyle.neutral3),
            ],
            const SizedBox(height: 12),
            _MapAppRow(
              label: R.string.booking_map_google.tr(),
              icon: Icons.location_on,
              iconColor: R.color.red,
              iconBackground: R.color.white,
              onTap: () => _open(context, _googleDirections(branch)),
            ),
            const SizedBox(height: 12),
            if (showApple) ...[
              _MapAppRow(
                label: R.string.booking_map_apple.tr(),
                icon: Icons.navigation,
                iconColor: R.color.white,
                iconBackground: R.color.green,
                onTap: () => _open(context, _appleDirections(branch)),
              ),
              const SizedBox(height: 12),
            ],
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  R.string.cancel.tr(),
                  style: R.style.boldNormalStyle
                      .copyWith(color: R.color.accentColor, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapAppRow extends StatelessWidget {
  const _MapAppRow({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: R.color.color0xffDADEDF),
    );
    return Semantics(
      button: true,
      child: Material(
        color: R.color.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: R.color.color0xffDADEDF),
                  ),
                  child: Icon(icon, size: 22, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: R.style.boldNormalStyle.copyWith(fontSize: 15),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.north_east, size: 18, color: R.color.grey_2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
