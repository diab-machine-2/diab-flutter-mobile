import 'package:easy_localization/easy_localization.dart';
import 'package:medical/res/R.dart';

enum ScreenList {
  BLOOD_SUGAR,
  BLOOD_PRESSURE,
  WEIGHT,
  EMOTION,
  FOOD,
  EXERCISE,
  HBA1C
}

List<String> _dayPeriodLabels() => ['7', '14', '30', '90']
    .map((days) => R.string.filter_day.tr(args: [days]))
    .toList();

List<String> _monthPeriodLabels() =>
    [R.string.sau_thang.tr(), R.string.mot_nam.tr(), R.string.hai_nam.tr()];

/// Period label -> index in its filter list, in the current language.
///
/// A getter, so it follows the active language. It used to be a top-level
/// map, built once in whatever language was active on first use.
Map<String, int> get valueOfSelectedFilter => {
      for (final (i, label) in _dayPeriodLabels().indexed) label: i,
      for (final (i, label) in _monthPeriodLabels().indexed) label: i,
    };

/// Labels stored in "homeFilters" by earlier sessions, in either language.
/// These are stored values to recognise, not text shown to the user.
const Map<String, int> _storedPeriodLabels = {
  '7 ngày': 0,
  '14 ngày': 1,
  '30 ngày': 2,
  '90 ngày': 3,
  'Past 7 days': 0,
  'Past 14 days': 1,
  'Past 30 days': 2,
  'Past 90 days': 3,
  '6 tháng': 0,
  '1 năm': 1,
  '2 năm': 2,
  '6 months': 0,
  'One year': 1,
  '2 years': 2,
};

/// The period index of [label], or [fallback] when it is not a known label
/// (stored in another language, or missing).
int periodIndexOf(String? label, {required int fallback}) {
  if (label == null) return fallback;
  return valueOfSelectedFilter[label] ?? _storedPeriodLabels[label] ?? fallback;
}

/// The index each screen uses when nothing valid is stored: 30 days, or one
/// year for HbA1c.
int defaultPeriodIndex(ScreenList screen) =>
    screen == ScreenList.HBA1C ? 1 : 2;

/// The label, in the current language, for [index] in [screen]'s filter
/// list; the default period's label when [index] is out of range.
String periodLabelOf(ScreenList screen, int index) {
  final labels = screen == ScreenList.HBA1C
      ? _monthPeriodLabels()
      : _dayPeriodLabels();
  if (index < 0 || index >= labels.length) {
    return labels[defaultPeriodIndex(screen)];
  }
  return labels[index];
}
