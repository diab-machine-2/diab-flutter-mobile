import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/common/booking_support_sheet.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:url_launcher/url_launcher.dart';

/// Whether the selected branch shows a Google Static Maps picture (HF2b
/// option a, product question 7: no map SDK).
///
/// Off by default: every key the app ships currently gets HTTP 403 from the
/// Static Maps API (billing is not enabled on the Cloud project), so the
/// picture would always show the 2e error box. Until that is fixed the row
/// shows a compact address block with "Chỉ đường" instead. Turn it on with
/// `--dart-define=BOOKING_STATIC_MAP=true`.
const bool kBookingStaticMapEnabled =
    bool.fromEnvironment('BOOKING_STATIC_MAP');

const double _mapHeight = 140;

/// Google Static Maps refuses sides above 640 (before `scale`).
const int _staticMapMaxSide = 640;

Future<bool> _launch(Uri uri, LaunchMode mode) => launchUrl(uri, mode: mode);

/// Builds the picture of [bookingStaticMapUri]. Tests swap it to stay off
/// the network.
@visibleForTesting
ImageProvider Function(Uri uri) bookingStaticMapImage =
    (uri) => NetworkImage(uri.toString());

// TODO(Q7): confirm which key, and enable billing + Static Maps API
String _staticMapKey() => Const.PLACE_KEY;

/// Static Maps picture of [branch], centred on it with one marker, for a box
/// of [size] logical pixels (each side capped at 640, drawn at scale 2).
/// Contains the API key: never log it.
@visibleForTesting
Uri bookingStaticMapUri(BookingBranch branch, Size size) {
  final point = '${branch.latitude},${branch.longitude}';
  int side(double v) => v.round().clamp(1, _staticMapMaxSide);
  return Uri.https('maps.googleapis.com', '/maps/api/staticmap', {
    'center': point,
    'zoom': '15',
    'size': '${side(size.width)}x${side(size.height)}',
    'scale': '2',
    'markers': point,
    'key': _staticMapKey(),
  });
}

/// HF2b: the map inside the selected branch row. Tapping it, or its
/// "Chỉ đường" pill, opens [showBookingMapAppsSheet]; there is no in-app
/// route. A failed map (2e) only shows an error box: it never blocks picking
/// the branch. A branch without coordinates shows nothing.
class BookingBranchMap extends StatelessWidget {
  BookingBranchMap({
    super.key,
    required this.branch,
    bool? staticMap,
    this.launcher,
  }) : staticMap = staticMap ?? kBookingStaticMapEnabled;

  final BookingBranch branch;
  final bool staticMap;
  final BookingLinkLauncher? launcher;

  void _openSheet(BuildContext context) =>
      showBookingMapAppsSheet(context, branch: branch, launcher: launcher);

  @override
  Widget build(BuildContext context) {
    if (!branch.hasLocation) return const SizedBox.shrink();
    if (staticMap) {
      return _StaticBranchMap(
          branch: branch, onOpen: () => _openSheet(context));
    }
    return _CompactBranchMap(branch: branch, onOpen: () => _openSheet(context));
  }
}

class _CompactBranchMap extends StatelessWidget {
  const _CompactBranchMap({required this.branch, required this.onOpen});

  final BookingBranch branch;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final address = branch.address?.trim() ?? '';
    // The branch row hides its address when this block shows: never empty.
    final label = address.isNotEmpty ? address : (branch.name ?? '');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: R.color.neutralBg1,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final place = Row(
          children: [
            Icon(Icons.location_on_outlined,
                size: 20, color: R.color.mainColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: R.style.normalTextStyle.neutral3,
              ),
            ),
          ],
        );
        final pill = _DirectionsPill(onTap: onOpen, outlined: true);
        // Inside a branch card on a small phone, or with large text, the
        // pill does not fit beside the address: it goes below it.
        final narrow = constraints.maxWidth <
            240 * MediaQuery.textScalerOf(context).scale(1);
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [place, const SizedBox(height: 8), pill],
          );
        }
        return Row(
          children: [
            Expanded(child: place),
            const SizedBox(width: 8),
            pill,
          ],
        );
      }),
    );
  }
}

class _StaticBranchMap extends StatefulWidget {
  const _StaticBranchMap({required this.branch, required this.onOpen});

  final BookingBranch branch;
  final VoidCallback onOpen;

  @override
  State<_StaticBranchMap> createState() => _StaticBranchMapState();
}

class _StaticBranchMapState extends State<_StaticBranchMap> {
  int _attempt = 0;
  ImageProvider? _image;

  void _retry() {
    _image?.evict();
    setState(() => _attempt++);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return SizedBox(
      height: _mapHeight,
      child: LayoutBuilder(builder: (context, constraints) {
        final image = _image = bookingStaticMapImage(bookingStaticMapUri(
          widget.branch,
          Size(constraints.maxWidth, _mapHeight),
        ));
        return ClipRRect(
          borderRadius: radius,
          child: Image(
            key: ValueKey(_attempt),
            image: image,
            width: double.infinity,
            height: _mapHeight,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, sync) {
              if (frame == null && !sync) {
                return const BookingSkeleton(height: _mapHeight, radius: 12);
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  // View only (2b notes): just the pill opens the sheet.
                  child,
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: _DirectionsPill(onTap: widget.onOpen),
                  ),
                ],
              );
            },
            errorBuilder: (context, _, __) => _MapErrorBox(onRetry: _retry),
          ),
        );
      }),
    );
  }
}

/// 2e: the map did not load. The branch list above keeps working.
class _MapErrorBox extends StatelessWidget {
  const _MapErrorBox({required this.onRetry});

  final VoidCallback onRetry;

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
            _Pill(
              label: R.string.retry.tr(),
              onTap: onRetry,
              outlined: true,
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
