@Tags(['regression'])
library;

import 'package:bot_toast/bot_toast.dart';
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
import 'package:medical/src/widget/Exercrises/exercrises_dashboard.dart';
import 'package:medical/src/widget/Food/food_detail_tabbar.dart';
import 'package:medical/src/widget/Food/nutrition_entry.dart';

import '../../helpers/fake_http.dart';
import '../../helpers/firebase_test_mocks.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/test_user.dart';

// Activity and nutrition are logged, not measured: their dashboards must show
// the "latest entry" Home shows, and nutrition must open the right screen at
// once instead of replacing its dashboard with the intro.

int _secondsAgo(int days) =>
    DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch ~/
    1000;

LastReading _entry(int? daysAgo) => LastReading(
    value: '320',
    unit: 'kcal',
    measuredAt: daysAgo == null ? null : _secondsAgo(daysAgo));

Map<String, dynamic> _empty(Uri uri) => {
      'data': uri.path.contains('/Exercise/Trend')
          ? {
              'total': 0.0,
              'target': 150.0,
              'targetTitle': '',
              'targetUnit': '',
              'trendItems': {'total': 0, 'page': 1, 'size': 0, 'items': []}
            }
          : uri.path.endsWith('/Nutrition/Summary')
              ? {'trendData': []}
              : uri.path.endsWith('/Nutrition/Input')
                  ? {'groups': []}
                  : [],
      'meta': {'canNext': false},
    };

Map<String, dynamic> _meals(List<int> daysAgo) => {
      'data': {
        'groups': [
          for (final days in daysAgo)
            {
              'date': _secondsAgo(days),
              'items': [
                {'id': '$days', 'timeFrameName': 'Bữa trưa', 'calories': 500}
              ],
            }
        ]
      }
    };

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
    final initToast = BotToastInit();
    await withFakeHttp((uri) {
      requests.add(uri);
      return _empty(uri);
    }, () async {
      await pumpLocalized(tester,
          home: ScreenUtilInit(
              designSize: const Size(375, 812),
              builder: (context, __) => initToast(
                  context,
                  Navigator(
                    onGenerateRoute: (settings) => MaterialPageRoute(
                      settings: settings,
                      builder: (_) =>
                          settings.name == NavigatorName.nutrient_intro_1st_page
                              ? const Text('INTRO')
                              : page,
                    ),
                  ))));
      for (var i = 0; i < 8; i++) {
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

  String? lastPeriod(String path) => requests
      .lastWhere((u) => u.path.contains(path))
      .queryParameters['periodFilterType'];

  Future<NutritionEntry> resolve(
          WidgetTester tester, Object? Function(Uri) respond,
          [Map<String, dynamic>? args]) async =>
      (await tester.runAsync(() => withFakeHttp((uri) {
            requests.add(uri);
            return respond(uri);
          }, () => NutritionEntry.resolve(args))))!;

  testWidgets('Home hands activity and nutrition values to their dashboards',
      (tester) async {
    await pumpLocalized(tester);
    final model = await tester.runAsync(() => withFakeHttp(
          (uri) => uri.path.endsWith('/App/Home')
              ? {
                  'data': {
                    'glucoseIndex': <String, dynamic>{},
                    'bloodPressureIndex': <String, dynamic>{},
                    'hbA1CIndex': <String, dynamic>{},
                    'exercise': {
                      'index': 120.0,
                      'unit': 'kcal',
                      'createDateTime': _secondsAgo(200),
                      'isDataNotEmpty': true,
                    },
                    'energyCard': {
                      'consumedEnergy': 650.0,
                      'consumedEnergyDateTime': _secondsAgo(120),
                    },
                  }
                }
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
    final exercise = model!.measurements![2];
    final nutrition = model.measurements![3];
    expect(exercise.navigatorName, NavigatorName.exercrise_dashboard);
    expect(LastReading.fromArgs(exercise.args)!.value, '120');
    expect(nutrition.value1, '650');
    expect(nutrition.navigatorName, NavigatorName.detail_food);
    expect(LastReading.fromArgs(nutrition.args)!.value, '650');
  });

  for (final daysAgo in [200, null]) {
    testWidgets('activity logged ${daysAgo ?? '?'} days ago => latest entry',
        (tester) async {
      await open(tester, ExercriseDashboard(lastReading: _entry(daysAgo)));
      expect(lastPeriod('/Trend/Duration'), '4');
      expect(lastPeriod('/Trend/Calo'), '4');
      expect(find.text(R.string.last_entry.tr()), findsOneWidget);
      expect(find.text(R.string.last_reading.tr()), findsNothing);
      expect(find.text('320'), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('activity opened elsewhere keeps the saved period',
      (tester) async {
    await open(tester, const ExercriseDashboard());
    final stored = await AppSettings.getPeriodByScreen(3);
    expect(lastPeriod('/Trend/Duration'), isNot('0'));
    expect(stored, isNotEmpty);
    expect(find.text(R.string.last_entry.tr()), findsNothing);
    await close(tester);
  });

  testWidgets('nutrition logged 200 days ago => latest entry, no intro',
      (tester) async {
    await open(tester, FoodDetailTabbarController(lastReading: _entry(200)));
    expect(lastPeriod('/Nutrition/Summary'), '4');
    expect(find.text('INTRO'), findsNothing);
    expect(find.text(R.string.last_entry.tr()), findsOneWidget);
    expect(find.text('320'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nutrition KPI with a value needs no request', (tester) async {
    final args = _entry(200).toArgs();
    final entry = await resolve(tester, _empty, args);
    expect(entry.route, NavigatorName.detail_food);
    expect(entry.args, args);
    expect(requests, isEmpty);
  });

  testWidgets('nutrition "--" and no meal in 90 days => intro directly',
      (tester) async {
    final entry = await resolve(tester, _empty);
    expect(entry.route, NavigatorName.nutrient_intro_1st_page);
    expect(lastPeriod('/Nutrition/Input'), '4');
  });

  testWidgets('nutrition "--" but logged 20 days ago => dashboard on 30 days',
      (tester) async {
    final entry = await resolve(tester, (_) => _meals([20, 60]));
    expect(entry.route, NavigatorName.detail_food);
    expect(entry.args, {NutritionEntry.periodArgKey: 3});
  });

  testWidgets('nutrition check fails => dashboard, never the intro',
      (tester) async {
    final entry = await resolve(tester, (_) => throw StateError('offline'));
    expect(entry.route, NavigatorName.detail_food);
  });
}
