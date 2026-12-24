import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/modal/home/last_reading.dart';

void main() {
  final now = DateTime(2026, 12, 22, 12);
  LastReading daysAgo(int days) => LastReading(
        value: '8,2',
        unit: 'mmol/L',
        measuredAt:
            now.subtract(Duration(days: days)).millisecondsSinceEpoch ~/ 1000,
      );

  test('keeps the current period when it contains the reading', () {
    expect(daysAgo(5).periodFrom(3, now: now), 3);
    expect(daysAgo(30).periodFrom(3, now: now), 3);
    expect(daysAgo(5).periodFrom(1, now: now), 1);
  });

  test('widens to the smallest period containing the reading', () {
    expect(daysAgo(10).periodFrom(1, now: now), 2);
    expect(daysAgo(31).periodFrom(3, now: now), 4);
    expect(daysAgo(45).periodFrom(3, now: now), 4);
  });

  test('older than 90 days => widest period', () {
    expect(daysAgo(200).periodFrom(3, now: now), 4);
  });

  test('no date => period unchanged', () {
    const reading = LastReading(value: '8,2', unit: 'mmol/L');
    expect(reading.periodFrom(3, now: now), 3);
    expect(reading.date, isNull);
  });

  test('args survive the JSON cache of Home', () {
    final reading = daysAgo(1);
    final args = jsonDecode(jsonEncode(reading.toArgs()));
    final restored = LastReading.fromArgs(args)!;
    expect(restored.value, reading.value);
    expect(restored.unit, reading.unit);
    expect(restored.measuredAt, reading.measuredAt);
  });

  test('other args => null', () {
    expect(LastReading.fromArgs({'type': 'input'}), isNull);
    expect(LastReading.fromArgs(null), isNull);
  });
}
