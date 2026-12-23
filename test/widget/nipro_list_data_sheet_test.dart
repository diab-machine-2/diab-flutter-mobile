import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/bloc/nipro/model/glucose_data.dart';
import 'package:medical/src/bloc/nipro/nipro_bloc.dart';
import 'package:medical/src/model/preference/app_preference.dart';

import '../helpers/fake_http.dart';
import '../helpers/firebase_test_mocks.dart';
import '../helpers/localized_app.dart';
import '../helpers/test_user.dart';

void main() {
  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
    await AppPreference.ensureInitialized();
    AppSettings.userInfo = buildTestUser();
  });

  testWidgets('measured glucose sheet keeps its title below the status bar',
      (tester) async {
    const topInset = 59.0; // iPhone with Dynamic Island
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    tester.view.padding = const FakeViewPadding(top: topInset, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: topInset, bottom: 34);
    addTearDown(tester.view.reset);

    final data = [
      GlucoseData(glucose: '120', date: '1704115320'),
      GlucoseData(glucose: '99', date: '1704092400'),
      GlucoseData(glucose: '92', date: '1704024000'),
    ];
    final bloc = NiproBloc();
    final toast = BotToastInit();

    await withFakeHttp(
        (_) => {
              'data': [
                for (final d in data)
                  {'glucose': d.glucose, 'createDate': d.date}
              ],
              'meta': <String, dynamic>{},
            }, () async {
      await pumpLocalized(
        tester,
        builder: (context, child) => BlocProvider.value(value: bloc, child: toast(context, child)),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => bloc.showListData(context, data),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 8; i++) {
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    });

    final title = find.text('Chỉ số đường huyết đã đo');
    expect(title, findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy,
        greaterThanOrEqualTo(topInset));
    expect(tester.getTopLeft(title).dy, greaterThan(topInset));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
