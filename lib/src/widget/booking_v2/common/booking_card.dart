import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// White rounded card of the booking flow.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(12);
    return Semantics(
      container: onTap != null || selected,
      button: onTap != null ? true : null,
      selected: selected ? true : null,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: R.color.cardShadowColor,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        // In front of the content, so selecting never moves the layout.
        foregroundDecoration: selected
            ? BoxDecoration(
                borderRadius: borderRadius,
                border: Border.all(color: R.color.mainColor, width: 1.5),
              )
            : null,
        child: Material(
          color: R.color.white,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
