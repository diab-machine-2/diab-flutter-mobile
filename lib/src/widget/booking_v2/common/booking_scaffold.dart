import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:medical/res/R.dart';

import 'booking_button.dart';

/// Page frame of the booking flow: gradient header, body, optional bottom
/// bar ([bottom] is wrapped in a [BookingBottomBar]).
class BookingScaffold extends StatelessWidget {
  const BookingScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.onBack,
    this.onSupport,
    this.bottom,
    this.backgroundColor,
  });

  final String title;
  final Widget body;

  /// Steps of the flow pass `popBookingStep`: a plain pop does nothing on
  /// the first step and ignores a booking being sent.
  final VoidCallback onBack;

  /// Shows the "Hỗ trợ" pill when set.
  final VoidCallback? onSupport;
  final Widget? bottom;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final bottom = this.bottom;
    final onSupport = this.onSupport;
    return Scaffold(
      backgroundColor: backgroundColor ?? R.color.backgroundColorNew,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 48,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: R.color.transparent,
        // Not SystemUiOverlayStyle.light: it also paints Android's
        // navigation bar black.
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: R.color.transparent,
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
        ),
        flexibleSpace: DecoratedBox(
          decoration: BoxDecoration(gradient: bookingGradient()),
          child: const SizedBox.expand(),
        ),
        leadingWidth: 44,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(Icons.arrow_back, color: R.color.white),
          onPressed: onBack,
        ),
        titleSpacing: 0,
        centerTitle: false,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: R.style.boldXXLargeStyle.copyWith(color: R.color.white),
        ),
        actions: [
          if (onSupport != null) _SupportPill(onPressed: onSupport),
          const SizedBox(width: 12),
        ],
      ),
      body: body,
      bottomNavigationBar:
          bottom == null ? null : BookingBottomBar(child: bottom),
    );
  }
}

class _SupportPill extends StatelessWidget {
  const _SupportPill({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // Same cap AppBar puts on its title: the toolbar height is fixed.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.34,
      child: Center(
        child: TextButton.icon(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: R.color.white,
            backgroundColor: R.color.white.withValues(alpha: 0.18),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 32),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          icon: Icon(
            Icons.phone_in_talk_rounded,
            size: 16,
            color: R.color.white,
          ),
          label: Text(
            R.string.support.tr(),
            style: R.style.semiBoldNormalStyle.copyWith(color: R.color.white),
          ),
        ),
      ),
    );
  }
}

/// White bar at the bottom of a step, above the system navigation area.
/// Takes one button or a Row of them.
class BookingBottomBar extends StatelessWidget {
  const BookingBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: R.color.white,
        boxShadow: [
          BoxShadow(
            color: R.color.cardShadowColor,
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: child,
        ),
      ),
    );
  }
}
