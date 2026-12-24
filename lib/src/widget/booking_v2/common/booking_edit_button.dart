import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// The pen that starts the choice again from the clinic: a round icon on
/// HF4, "✎ Sửa" on HF5. Null [onPressed] = ignored (booking being sent).
class BookingEditButton extends StatelessWidget {
  const BookingEditButton({
    super.key,
    required this.onPressed,
    this.showLabel = false,
  });

  final VoidCallback? onPressed;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(Icons.edit, size: 16, color: R.color.accentColor);
    final label = R.string.booking_edit.tr();
    if (!showLabel) {
      return IconButton(
        tooltip: label,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: R.color.backgroundColorNew,
          disabledBackgroundColor: R.color.backgroundColorNew,
          fixedSize: const Size.square(32),
          minimumSize: const Size.square(32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        icon: icon,
      );
    }
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: R.color.backgroundColorNew,
        disabledBackgroundColor: R.color.backgroundColorNew,
        shape: const StadiumBorder(),
        minimumSize: const Size(70, 28),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: icon,
      label: Text(
        label,
        style: R.style.boldNormalStyle.copyWith(color: R.color.accentColor),
      ),
    );
  }
}
