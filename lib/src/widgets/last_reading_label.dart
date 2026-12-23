import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/modal/home/last_reading.dart';

/// "Lần đo gần nhất" + value + date, shown on a KPI dashboard whose selected
/// period has no data although Home shows a value. [isEntry]: "Lần nhập gần
/// nhất", for KPIs that are logged rather than measured.
class LastReadingLabel extends StatelessWidget {
  const LastReadingLabel({
    super.key,
    required this.reading,
    this.isEntry = false,
  });

  final LastReading reading;
  final bool isEntry;

  @override
  Widget build(BuildContext context) {
    final date = reading.date;
    final muted = TextStyle(fontSize: 14, color: R.color.color0xff5E6566);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          (isEntry ? R.string.last_entry : R.string.last_reading).tr(),
          style: muted,
        ),
        const SizedBox(height: 4),
        Text(
          reading.value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: R.color.mainColor,
          ),
        ),
        Text(
          [
            reading.unit,
            if (date != null) DateFormat('dd/MM/yyyy').format(date),
          ].join(' \u2022 '),
          textAlign: TextAlign.center,
          style: muted,
        ),
      ],
    );
  }
}
