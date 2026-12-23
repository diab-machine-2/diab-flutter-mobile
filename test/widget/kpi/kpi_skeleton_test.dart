import 'dart:async';

import 'package:bot_toast/bot_toast.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/model/repository/weight_repository.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/BloodPressure/bloodPressure_detail_listing.dart';
import 'package:medical/src/widget/BloodSugar/bloodSugar_detail.dart';
import 'package:medical/src/widget/BloodSugar/bloodSugar_detail_tabbar_v2.dart';
import 'package:medical/src/widget/Bmi/bloc/bmi_bloc.dart';
import 'package:medical/src/widget/Bmi/views/bmi_on_boarding/bmi_on_boarding_page.dart';
import 'package:medical/src/widget/Exercrises/exercrises_detail_v2.dart';
import 'package:medical/src/widget/Food/nutrition_opening_page.dart';
import 'package:medical/src/widget/HbA1C/hba1c_dashboard.dart';
import 'package:medical/src/widget/HbA1C/hba1c_detail_page.dart';
import 'package:medical/src/widgets/kpi_skeleton.dart';

import '../../helpers/fake_http.dart';
import '../../helpers/firebase_test_mocks.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/test_user.dart';

// Opening a KPI showed a spinner (weight and nutrition: a full-screen loading
// overlay). Every first load now shows a skeleton of the screen instead.

Map<String, dynamic> _empty(Uri uri) => {
      'data': uri.path.endsWith('/Trend')
          ? {
              'trendItems': {'total': 0, 'page': 1, 'size': 0, 'items': []},
              'goodRange': <String, dynamic>{},
              'legends': [],
              'colors': [],
            }
          : uri.path.endsWith('/Nutrition/Input')
              ? {'groups': []}
              : [],
      'meta': {'canNext': false},
    };

void main() {
  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
    await AppPreference.ensureInitialized();
    AppSettings.userInfo = buildTestUser();
  });

  Widget app(Widget page) => ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, __) => Navigator(
            onGenerateRoute: (settings) => MaterialPageRoute(
                settings: settings,
                builder: (_) => settings.name == '/' || settings.name == null
                    ? page
                    : Text('ROUTE ${settings.name}')),
          ));

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  final screens = <String, (Widget Function(), Type)>{
    'glucose dashboard': (BloodSugarDetailTabbarController.new, KpiChartSkeleton),
    'glucose list': (BloodSugarDetailController.new, KpiListSkeleton),
    'BP list': (() => BloodPressureDetailListingController(initPeriodFilterType: 3), KpiListSkeleton),
    'HbA1c dashboard': (HbA1cDashboard.new, KpiChartSkeleton),
    'activity list': (
      () => ExercrisesDetailV2(periodFilterType: 1),
      KpiListSkeleton
    ),
    'HbA1c list': (HbA1cDetailPage.new, KpiListSkeleton),
  };
  screens.forEach((name, screen) {
    testWidgets('$name loads behind a skeleton, no spinner', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 1800);
      addTearDown(tester.view.reset);
      // Answers held back: only the loading state is on screen.
      final gate = Completer<void>();
      await withFakeHttp(_empty, gate: gate.future, () async {
        await pumpLocalized(tester,
            builder: BotToastInit(), home: app(screen.$1()));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(screen.$2), findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(R.string.no_data_available.tr()), findsNothing);
        await tester.pumpWidget(const SizedBox());
        gate.complete();
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      });
      await close(tester);
    });
  });

  testWidgets('weight loads behind a skeleton, not an overlay, then shows',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1800);
    addTearDown(tester.view.reset);
    await withFakeHttp(_empty, () async {
      await pumpLocalized(tester, builder: BotToastInit());
      await tester.pumpWidget(const SizedBox());
      await pumpLocalized(tester,
          builder: BotToastInit(),
          home: app(BlocProvider(
              create: (_) => BmiBloc(WeightRepository.instance),
              child: BmiOnBoardingPage())));
      var sawSkeleton = false;
      for (var i = 0; i < 10; i++) {
        sawSkeleton |= find.byType(KpiDashboardSkeleton).evaluate().isNotEmpty;
        if (sawSkeleton && find.byType(KpiDashboardSkeleton).evaluate().isNotEmpty) {
          expect(find.byType(CircularProgressIndicator), findsNothing);
        }
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(sawSkeleton, isTrue);
      expect(find.byType(KpiDashboardSkeleton), findsNothing);
      expect(find.text(R.string.glucose_intro_help_title.tr()), findsOneWidget);
    });
    await close(tester);
  });

  testWidgets('nutrition "--": skeleton, then the right screen in its place',
      (tester) async {
    late NavigatorState navigator;
    await withFakeHttp(_empty, () async {
      await pumpLocalized(tester,
          builder: BotToastInit(),
          home: app(Builder(builder: (context) {
            navigator = Navigator.of(context);
            return const Text('HOME');
          })));
      await tester.pump();
      navigator.push(
          MaterialPageRoute(builder: (_) => const NutritionOpeningPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(KpiDashboardSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      for (var i = 0; i < 6; i++) {
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    });
    expect(find.byType(NutritionOpeningPage), findsNothing);
    // No meal ever logged: the intro, and one step back is Home.
    expect(find.text('ROUTE ${NavigatorName.nutrient_intro_1st_page}'),
        findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    await close(tester);
  });
}
