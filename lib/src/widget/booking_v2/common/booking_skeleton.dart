import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

import 'booking_card.dart';

/// Grey placeholder block (2f, 3f). Pulses inside a [BookingSkeletonGroup],
/// static outside of one. Fills the width when [width] is null.
class BookingSkeleton extends StatelessWidget {
  const BookingSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final pulse = _SkeletonPulse.maybeOf(context);
    if (pulse == null) return _block(1);
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, __) => _block(pulse.value),
    );
  }

  Widget _block(double opacity) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: R.color.bookingSkeleton.withValues(alpha: opacity),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Pulses every [BookingSkeleton] below it from a single controller. Only
/// the blocks fade, so white cards between them stay solid. Screen readers
/// get one "loading" label instead of the blocks.
class BookingSkeletonGroup extends StatefulWidget {
  const BookingSkeletonGroup({super.key, required this.child});

  final Widget child;

  @override
  State<BookingSkeletonGroup> createState() => _BookingSkeletonGroupState();
}

class _BookingSkeletonGroupState extends State<BookingSkeletonGroup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final Animation<double> _opacity = _controller.drive(
    Tween<double>(begin: 1, end: 0.45)
        .chain(CurveTween(curve: Curves.easeInOut)),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: R.string.loading.tr(),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: _SkeletonPulse(opacity: _opacity, child: widget.child),
        ),
      ),
    );
  }
}

class _SkeletonPulse extends InheritedWidget {
  const _SkeletonPulse({required this.opacity, required super.child});

  final Animation<double> opacity;

  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonPulse>()?.opacity;

  @override
  bool updateShouldNotify(_SkeletonPulse oldWidget) =>
      opacity != oldWidget.opacity;
}

/// Loading clinic card (2f): logo, three lines, then [rows] branch blocks.
class BookingCardSkeleton extends StatelessWidget {
  const BookingCardSkeleton({super.key, this.rows = 1});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return BookingCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookingSkeleton(width: 48, height: 48, radius: 12),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SkeletonLine(widthFactor: 0.85),
                    SizedBox(height: 8),
                    _SkeletonLine(widthFactor: 0.62),
                    SizedBox(height: 8),
                    _SkeletonLine(widthFactor: 0.42),
                  ],
                ),
              ),
            ],
          ),
          for (var i = 0; i < rows; i++)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: BookingSkeleton(height: 52, radius: 12),
            ),
        ],
      ),
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
        widthFactor: widthFactor,
        child: const BookingSkeleton(),
      );
}
