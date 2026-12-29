import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// Five stars, [score] of them filled (rounded).
class BookingStars extends StatelessWidget {
  const BookingStars({super.key, required this.score});

  final double score;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            i < score.round() ? Icons.star_rounded : Icons.star_border_rounded,
            size: 14,
            color: R.color.color0xffE5B440,
          ),
      ],
    );
  }
}
