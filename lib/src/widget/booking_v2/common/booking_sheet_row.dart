import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// Outlined choice of the flow's bottom sheets (HT1 support, 4c photo
/// source): a round icon and a bold label.
class BookingSheetRow extends StatelessWidget {
  const BookingSheetRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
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
                CircleAvatar(
                  radius: 20,
                  backgroundColor: R.color.backgroundColorNew,
                  child: Icon(icon, size: 20, color: R.color.accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: R.style.boldNormalStyle.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
