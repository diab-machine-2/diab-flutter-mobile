@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/widget/home/fliter_enum.dart';

import '../helpers/localized_app.dart';

// Crashlytics B1 (Null check operator in loadFilter / getPeriodByScreen):
// "homeFilters" stores translated labels ("30 ngày" / "Past 30 days") and
// valueOfSelectedFilter was a top-level map built once in whatever language
// was active on first use. A label saved in the other language was not a key,
// and valueOfSelectedFilter[label]! threw.

const _vietnameseLabels = [
  '7 ngày', // BLOOD_SUGAR
  '14 ngày', // BLOOD_PRESSURE
  '30 ngày', // WEIGHT
  '90 ngày', // EMOTION
  '7 ngày', // FOOD
  '14 ngày', // EXERCISE
  '2 năm', // HBA1C
];

void main() {
  setUpAll(() async {
    await initTestLocalization();
    await AppPreference.ensureInitialized();
  });

  setUp(() => appPreference.removeData('homeFilters'));

  testWidgets('labels saved in Vietnamese, app now in English',
      (tester) async {
    appPreference.setData('homeFilters', _vietnameseLabels);
    await pumpLocalized(tester, locale: const Locale('en'));

    expect(await AppSettings.getPeriodByScreen(ScreenList.BLOOD_SUGAR.index),
        '1');
    expect(await AppSettings.getPeriodByScreen(ScreenList.EMOTION.index), '4');
    expect(await AppSettings.getPeriodByScreen(ScreenList.HBA1C.index), '3');

    final filters = await AppSettings.getHomeFilters();
    expect(filters[ScreenList.BLOOD_SUGAR.index], 'Past 7 days');
    expect(filters[ScreenList.HBA1C.index], '2 years');
    expect(periodIndexOf(filters[ScreenList.WEIGHT.index], fallback: -1), 2);
  });

  testWidgets('unknown or short stored list: defaults per screen',
      (tester) async {
    appPreference.setData('homeFilters', ['garbage']);
    await pumpLocalized(tester, locale: const Locale('vi'));

    final filters = await AppSettings.getHomeFilters();
    expect(filters, hasLength(ScreenList.values.length));
    expect(filters[ScreenList.BLOOD_SUGAR.index], '30 ngày');
    expect(filters[ScreenList.HBA1C.index], '1 năm');
    expect(await AppSettings.getPeriodByScreen(ScreenList.FOOD.index), '3');
  });

  testWidgets('nothing stored: same defaults as before', (tester) async {
    await pumpLocalized(tester, locale: const Locale('en'));

    final filters = await AppSettings.getHomeFilters();
    expect(filters.take(6), everyElement('Past 30 days'));
    expect(filters[ScreenList.HBA1C.index], 'One year');
  });
}
