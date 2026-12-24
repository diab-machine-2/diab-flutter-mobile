@Tags(['regression'])
library;

import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/bloc/home/home_bloc.dart';
import 'package:medical/src/modal/home/last_reading.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/BloodPressure/bloodPressure_detail_tabbar_v2.dart';
import 'package:medical/src/widget/BloodSugar/bloodSugar_detail_tabbar_v2.dart';
import 'package:medical/src/widgets/last_reading_label.dart';

import '../../helpers/fake_http.dart';
import '../../helpers/firebase_test_mocks.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/test_user.dart';

// Home shows the latest KPI value whatever its age. Tapping it used to open a
// dashboard on 30 days (empty for an older reading), and for blood pressure
// older than 90 days the intro meant for users who never measured.

int _secondsAgo(int days) =>
    DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch ~/
    1000;

Map<String, dynamic> _homeJson({int bpDaysAgo = 200, double systolic = 128}) =>
    {
      'glucoseIndex': {
        'index': 148.0,
        'indexMmoll': 8.2,
        'color': '#008479',
        'createDateTime': _secondsAgo(45),
      },
      'bloodPressureIndex': {
        'systolic': systolic,
        'diastolic': 82.0,
        'colorSystolic': '#008479',
        'colorDiastolic': '#008479',
        'unit': 'mmHg',
        'createDateTime': _secondsAgo(bpDaysAgo),
      },
      'hbA1CIndex': <String, dynamic>{},
      'weightCard': {'weight': 60.5, 'weightDateTime': _secondsAgo(45)},
    };

Map<String, dynamic> _empty(Uri uri) {
  final trend = {
    'trendItems': {'total': 0, 'page': 1, 'size': 0, 'items': []},
    'goodRange': <String, dynamic>{},
    'legends': [],
    'colors': [],
  };
  const attributes = {
    'fontColor': '#008479',
    'borderColor': '#008479',
    'backgroundColor': '#FFFFFF',
  };
  return {
    'data': uri.path.endsWith('/Trend')
        ? trend
        : uri.path.endsWith('/Glucose/Distribution')
            ? {
                'totalCount': 0,
                for (final k in ['lowest', 'average', 'highest']) ...{
                  k: 0.0,
                  '${k}Mmoll': 0.0,
                  '${k}Color': '#008479',
                },
                for (final k in ['veryLow', 'low', 'good', 'high', 'veryHigh'])
                  ...{
                    '${k}Count': 0,
                    '${k}Color': '#008479',
                    '${k}AttributesColor': attributes,
                  },
              }
            : [],
    'meta': {'canNext': false},
  };
}

void main() {
  late List<Uri> requests;

  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
    await AppPreference.ensureInitialized();
    AppSettings.userInfo = buildTestUser();
  });
  setUp(() => requests = []);

  Future<void> open(WidgetTester tester, Widget page) async {
    // Wide: the test font is much wider than the real one.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1800);
    addTearDown(tester.view.reset);
    await withFakeHttp((uri) {
      requests.add(uri);
      return _empty(uri);
    }, () async {
      await pumpLocalized(tester,
          home: ScreenUtilInit(
              designSize: const Size(375, 812),
              builder: (_, __) => Navigator(
            onGenerateRoute: (settings) => MaterialPageRoute(
              settings: settings,
              builder: (_) => settings.name ==
                      NavigatorName.blood_pressure_intro_1st_page
                  ? const Text('INTRO')
                  : page,
            ),
          )));
      for (var i = 0; i < 6; i++) {
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  LastReading reading(String value, int daysAgo) => LastReading(
      value: value, unit: 'unit', measuredAt: _secondsAgo(daysAgo));

  Iterable<String?> trendPeriods() => requests
      .where((u) => u.path.endsWith('/Trend'))
      .map((u) => u.queryParameters['periodFilterType']);

  testWidgets('Home: old BP opens the dashboard, args survive the cache',
      (tester) async {
    await pumpLocalized(tester);
    final model = await tester.runAsync(() => withFakeHttp(
          (uri) => uri.path.endsWith('/App/Home')
              ? {'data': _homeJson()}
              : _empty(uri),
          () async {
            final bloc = HomeBloc();
            final loaded = bloc.stream
                .where((s) => s is HomeLoaded && s.model.measurements != null)
                .cast<HomeLoaded>()
                .first
                .timeout(const Duration(seconds: 5));
            bloc.add(FetchHome());
            return (await loaded).model;
          },
        ));
    final glucose = model!.measurements![0];
    final bp = model.measurements![1];
    final weight = model.inlineMeasurements![1];
    expect(bp.navigatorName, NavigatorName.detail_blood_pressure);
    expect(LastReading.fromArgs(bp.args)!.value, '128/82');
    expect(glucose.navigatorName, NavigatorName.detail_blood_sugar);
    expect(LastReading.fromArgs(glucose.args)!.periodFrom(3), 4);
    expect(LastReading.fromArgs(weight.args)!.value, '60,5');
    expect(() => jsonEncode(model.toJson()), returnsNormally);
  });

  testWidgets('glucose measured 45 days ago => 90 days, never 30',
      (tester) async {
    await open(
        tester,
        BloodSugarDetailTabbarController(
            data: reading('8,2', 45).toArgs()));
    expect(trendPeriods(), isNotEmpty);
    expect(trendPeriods().toSet(), {'4'});
    expect(find.byType(LastReadingLabel), findsOneWidget);
    expect(find.text('8,2'), findsOneWidget);
    await close(tester);
  });

  testWidgets('glucose without a Home reading keeps 30 days', (tester) async {
    await open(tester, BloodSugarDetailTabbarController());
    expect(trendPeriods().toSet(), {'3'});
    expect(find.byType(LastReadingLabel), findsNothing);
    await close(tester);
  });

  testWidgets('BP older than 90 days stays on the dashboard', (tester) async {
    await open(
        tester,
        BloodPressureDetailTabbarController(
            lastReading: reading('128/82', 200)));
    expect(trendPeriods().toSet(), {'4'});
    expect(find.text('INTRO'), findsNothing);
    expect(find.text(R.string.last_reading.tr()), findsOneWidget);
    expect(find.text('128/82'), findsOneWidget);
    await close(tester);
  });

  testWidgets('BP never measured still goes to the intro', (tester) async {
    await open(tester, BloodPressureDetailTabbarController());
    expect(find.text('INTRO'), findsOneWidget);
    await close(tester);
  });
}
