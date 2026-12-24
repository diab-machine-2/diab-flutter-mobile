import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';

import 'booking_date_format.dart';

/// Calendar-page tile (HF5, HF9): month on a filled header, day, weekday.
class BookingDateTile extends StatelessWidget {
  const BookingDateTile({super.key, required this.date});

  /// Clinic wall time (`BookingTime.wall`).
  final DateTime date;

  static const _width = 72.0;
  static const _minHeight = 96.0;
  static const _radius = 14.0;
  static const _border = 2.0;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    return Semantics(
      label: bookingFullDate(date, locale),
      excludeSemantics: true,
      child: Container(
        width: _width,
        constraints: const BoxConstraints(minHeight: _minHeight),
        decoration: BoxDecoration(
          color: R.color.white,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: R.color.accentColor, width: _border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 3),
              decoration: BoxDecoration(
                color: R.color.accentColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(_radius - _border),
                ),
              ),
              child: _line(
                bookingMonthYear(date),
                R.style.boldSmallStyle.copyWith(color: R.color.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              child: Column(
                children: [
                  _line(
                    date.day.toString().padLeft(2, '0'),
                    R.style.boldXXLargeStyle.copyWith(
                      color: R.color.accentColor,
                      fontSize: 38,
                      height: 1.15,
                    ),
                  ),
                  _line(
                    bookingWeekday(date, locale),
                    R.style.smallTextStyle.neutral3,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The tile keeps its width at any text size, so a long line shrinks.
  Widget _line(String text, TextStyle style) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, style: style),
      );
}
