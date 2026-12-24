import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_button.dart';

/// Full-area "could not load" state, with a retry when [onRetry] is given.
class BookingErrorView extends StatelessWidget {
  const BookingErrorView({super.key, required this.failure, this.onRetry});

  final BookingFailure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return _StateMessage(
      icon: failure.isOffline
          ? Icons.wifi_off_rounded
          : Icons.error_outline_rounded,
      title: R.string.booking_load_error_title.tr(),
      message: failure.displayMessage,
      action: onRetry == null
          ? null
          : BookingButton(label: R.string.retry.tr(), onPressed: onRetry),
    );
  }
}

/// Full-area empty state (DS3).
class BookingEmptyView extends StatelessWidget {
  const BookingEmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) =>
      _StateMessage(icon: icon, title: title, message: message);
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    final action = this.action;
    // No LayoutBuilder: it would break SliverFillRemaining, which measures
    // intrinsic heights. Center + scroll view handles bounded heights
    // (scrolls) and unbounded ones (hugs the content) alike.
    return Center(
      child: SingleChildScrollView(
        // The surrounding page may own the primary controller.
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: R.color.homeShortcutCircleBorder,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: R.color.main_1),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: R.style.boldLargeStyle.copyWith(fontSize: 17),
            ),
            if (message != null && message.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: R.style.normalTextStyle
                    .copyWith(color: R.color.color0xff5E6566),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: action,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline error above the content it failed for (5e).
class BookingErrorBanner extends StatelessWidget {
  const BookingErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    // Appears after a tap on the submit button, so announce it.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: R.color.color0xffFDE9E9,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: R.color.bookingDangerBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.error, size: 22, color: R.color.attentionText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: R.style.normalTextStyle
                    .copyWith(color: R.color.attentionText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
