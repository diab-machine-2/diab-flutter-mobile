import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

/// "Giữ chỗ còn 08:42" on an appointment waiting for payment, against the
/// server's clock. [onExpired] runs once, when the time is over.
class BookingHoldCountdown extends StatefulWidget {
  const BookingHoldCountdown({
    super.key,
    required this.clock,
    required this.deadline,
    this.onExpired,
  });

  final BookingClock clock;

  /// `holdExpiresAt`.
  final String deadline;
  final VoidCallback? onExpired;

  @override
  State<BookingHoldCountdown> createState() => _BookingHoldCountdownState();
}

class _BookingHoldCountdownState extends State<BookingHoldCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(BookingHoldCountdown old) {
    super.didUpdateWidget(old);
    if (old.deadline != widget.deadline) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _isOver =>
      (widget.clock.remainingUntil(widget.deadline) ?? Duration.zero) ==
      Duration.zero;

  void _start() {
    _timer?.cancel();
    // Already over when it appears: whoever shows it has just asked the
    // server, asking again would loop.
    if (_isOver) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {});
      if (!_isOver) return;
      timer.cancel();
      widget.onExpired?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final left =
        widget.clock.remainingUntil(widget.deadline) ?? Duration.zero;
    String two(int v) => v.toString().padLeft(2, '0');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: R.color.bookingStatusWarningBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        left == Duration.zero
            ? R.string.booking_payment_expired_title.tr()
            : R.string.booking_hold_left.tr(
                args: ['${two(left.inMinutes)}:${two(left.inSeconds % 60)}']),
        style:
            R.style.boldNormalStyle.copyWith(color: R.color.color0xff95682E),
      ),
    );
  }
}
