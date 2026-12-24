import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:url_launcher/url_launcher.dart';

import 'booking_sheet_row.dart';

/// Opens [uri] outside the app; false when no app took it.
typedef BookingLinkLauncher = Future<bool> Function(Uri uri, LaunchMode mode);

Future<bool> _launch(Uri uri, LaunchMode mode) => launchUrl(uri, mode: mode);

/// Whether the server configured a support channel we can open. Screens hide
/// "Hỗ trợ" when it did not.
bool bookingHasSupport(BookingConfig? config) =>
    _hotlineUri(config) != null || _zaloUri(config) != null;

/// HT1. Channels come only from the server's [config]; one that is missing
/// or unusable has no row, and with none at all the sheet does not open.
Future<void> showBookingSupportSheet(
  BuildContext context, {
  required BookingConfig? config,
  String? message,
  BookingLinkLauncher launcher = _launch,
}) async {
  if (!bookingHasSupport(config)) return;
  await showModalBottomSheet<void>(
    context: context,
    // The flow runs in a nested Navigator: cover its header too.
    useRootNavigator: true,
    useSafeArea: true,
    // Grows past half the screen, for large text.
    isScrollControlled: true,
    backgroundColor: R.color.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _BookingSupportSheet(
      hotline: config?.supportHotline?.trim() ?? '',
      hotlineUri: _hotlineUri(config),
      zaloUri: _zaloUri(config),
      message: message,
      launcher: launcher,
    ),
  );
}

Uri? _hotlineUri(BookingConfig? config) {
  final number = config?.supportHotline?.replaceAll(RegExp(r'[^0-9+]'), '');
  if (number == null || !number.contains(RegExp(r'[0-9]'))) return null;
  return Uri(scheme: 'tel', path: number);
}

Uri? _zaloUri(BookingConfig? config) {
  final uri = Uri.tryParse(config?.zaloOaUrl?.trim() ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  return uri.isScheme('https') || uri.isScheme('zalo') ? uri : null;
}

class _BookingSupportSheet extends StatelessWidget {
  const _BookingSupportSheet({
    required this.hotline,
    required this.hotlineUri,
    required this.zaloUri,
    required this.message,
    required this.launcher,
  });

  final String hotline;
  final Uri? hotlineUri;
  final Uri? zaloUri;
  final String? message;
  final BookingLinkLauncher launcher;

  Future<void> _open(BuildContext context, Uri uri, LaunchMode mode) async {
    var opened = false;
    try {
      opened = await launcher(uri, mode);
    } catch (_) {
      // No app handles the link: same message as a refusal.
    }
    if (opened || !context.mounted) return;
    Message.showToastMessage(
        context, R.string.booking_support_open_failed.tr());
    // The toast waits for the next frame, and an idle sheet draws none.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final hotlineUri = this.hotlineUri;
    final zaloUri = this.zaloUri;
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
              R.string.booking_support_title.tr(),
              style:
                  R.style.boldXLargeStyle.copyWith(color: R.color.accentColor),
            ),
            const SizedBox(height: 8),
            Text(
              message ?? R.string.booking_support_message.tr(),
              style: R.style.normalTextStyle.neutral3,
            ),
            const SizedBox(height: 12),
            if (hotlineUri != null) ...[
              BookingSheetRow(
                icon: Icons.phone_in_talk,
                label: R.string.booking_support_call.tr(args: [hotline]),
                onTap: () =>
                    _open(context, hotlineUri, LaunchMode.platformDefault),
              ),
              const SizedBox(height: 12),
            ],
            if (zaloUri != null) ...[
              BookingSheetRow(
                icon: Icons.sms,
                label: R.string.booking_support_zalo.tr(),
                onTap: () =>
                    _open(context, zaloUri, LaunchMode.externalApplication),
              ),
              const SizedBox(height: 12),
            ],
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  R.string.close.tr(),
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
