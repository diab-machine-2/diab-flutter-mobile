import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// Dashed divider (HF5).
class BookingDashedLine extends StatelessWidget {
  const BookingDashedLine({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 1,
        width: double.infinity,
        child: CustomPaint(painter: _DashPainter(R.color.color0xffDADEDF)),
      );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0),
          Offset((x + 4).clamp(0, size.width).toDouble(), 0), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}
