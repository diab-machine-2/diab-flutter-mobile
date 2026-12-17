@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/login/register.dart';

import '../../helpers/firebase_test_mocks.dart';
import '../../helpers/localized_app.dart';

// Crashlytics B4 (Null check operator in submitUpdatePassword): the phone and
// password fields lost their `key:` in e267ffa9, but the validation still
// called phoneKey.currentState! / passwordKey.currentState!, so tapping
// "Tiếp tục" with an empty or invalid field crashed instead of showing why.

// The message row in TextFieldCustom has no Expanded, and the test font (Ahem)
// is wider than the real one, so showing a message overflows here. Only a
// layout overflow is tolerated; the null-check crash is not.
final _noErrorButOverflow = anyOf(
  isNull,
  isA<FlutterError>()
      .having((e) => e.message, 'message', contains('overflowed')),
);

void main() {
  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
  });

  Future<void> pumpRegister(WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpLocalized(tester, home: const RegisterController());
    await tester.pumpAndSettle();
  }

  testWidgets('empty phone: shows the message, no crash', (tester) async {
    await pumpRegister(tester);

    await tester.tap(find.text('Tiếp tục'));
    await tester.pump();

    expect(tester.takeException(), _noErrorButOverflow);
    expect(find.text('Bạn chưa nhập số điện thoại'), findsOneWidget);
  });

  testWidgets('phone but no password: shows the message, no crash',
      (tester) async {
    await pumpRegister(tester);

    await tester.enterText(find.byType(TextField).first, '0900000000');
    await tester.tap(find.text('Tiếp tục'));
    await tester.pump();

    expect(tester.takeException(), _noErrorButOverflow);
    expect(find.text('Bạn chưa nhập mật khẩu'), findsOneWidget);
  });
}
