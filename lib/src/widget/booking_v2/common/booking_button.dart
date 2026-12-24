import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

enum BookingButtonVariant { primary, outline, danger, outlineDanger }

/// Diagonal green gradient of the header and the primary button.
LinearGradient bookingGradient({double opacity = 1}) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      transform: const _FollowBoxShape(),
      colors: [
        R.color.greenGradientTop02.withValues(alpha: opacity),
        R.color.greenGradientBottom.withValues(alpha: opacity),
      ],
    );

/// Figma stretches the gradient with its box; Flutter keeps the colour lines
/// perpendicular to the diagonal, which on these wide boxes looks purely
/// left to right. Rescales so that progress = 0.72 x/width + 0.83 y/height,
/// as measured on the design.
class _FollowBoxShape extends GradientTransform {
  const _FollowBoxShape();

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return null;
    final w2 = bounds.width * bounds.width;
    final h2 = bounds.height * bounds.height;
    return Matrix4.identity()
      ..translate(bounds.left, bounds.top)
      ..scale(w2 / (0.72 * (w2 + h2)), h2 / (0.83 * (w2 + h2)))
      ..translate(-bounds.left, -bounds.top);
  }
}

/// The booking flow's button. Takes the width its parent gives it, or hugs
/// the label where the width is unbounded (a plain child of a Row).
class BookingButton extends StatelessWidget {
  const BookingButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.variant = BookingButtonVariant.primary,
  });

  static const double height = 44;

  final String label;

  /// null = disabled.
  final VoidCallback? onPressed;

  /// Shows a spinner and ignores taps (5d).
  final bool loading;
  final BookingButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final borderRadius = BorderRadius.circular(20);
    final foreground = _foreground;

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      child: SizedBox(
        height: height,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: _decoration(borderRadius),
            child: InkWell(
              onTap: enabled ? onPressed : null,
              borderRadius: borderRadius,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Center(
                  // Shrinks instead of cutting: labels carry the picked time.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (loading) ...[
                          SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: foreground,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Text(
                          label,
                          maxLines: 1,
                          style: R.style.boldLargeStyle
                              .copyWith(color: foreground, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get _disabled => onPressed == null && !loading;

  Color get _foreground {
    if (_disabled) return R.color.bookingDisabledText;
    return switch (variant) {
      BookingButtonVariant.primary ||
      BookingButtonVariant.danger =>
        R.color.white,
      BookingButtonVariant.outline => R.color.mainColor,
      BookingButtonVariant.outlineDanger => R.color.attentionText,
    };
  }

  BoxDecoration _decoration(BorderRadius borderRadius) {
    if (_disabled) {
      return BoxDecoration(
        color: R.color.color0xffDADEDF,
        borderRadius: borderRadius,
      );
    }
    final opacity = loading ? 0.55 : 1.0;
    return switch (variant) {
      BookingButtonVariant.primary => BoxDecoration(
          borderRadius: borderRadius,
          gradient: bookingGradient(opacity: opacity),
        ),
      BookingButtonVariant.danger => BoxDecoration(
          color: R.color.attentionText.withValues(alpha: opacity),
          borderRadius: borderRadius,
        ),
      BookingButtonVariant.outline ||
      BookingButtonVariant.outlineDanger =>
        BoxDecoration(
          color: R.color.white,
          borderRadius: borderRadius,
          border: Border.all(color: _foreground.withValues(alpha: opacity)),
        ),
    };
  }
}
