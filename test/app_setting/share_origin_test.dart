@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/app_setting/app_sharing.dart';

// Crashlytics A4 (PlatformException sharePositionOrigin): AppShare passed the
// caller's whole widget box as the iPad popover anchor. share_plus rejects a
// rect that is empty or not fully inside the screen, and the box was often
// partly scrolled off screen, zero-sized, or from an unmounted context.

void main() {
  late Rect screen;

  setUp(() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView!;
    screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  });

  bool isAcceptedByIOS(Rect r) =>
      r.width > 0 &&
      r.height > 0 &&
      r.left >= screen.left &&
      r.top >= screen.top &&
      r.right <= screen.right &&
      r.bottom <= screen.bottom;

  Future<BuildContext> pumpBox(WidgetTester tester,
      {required double top, double height = 200}) async {
    late BuildContext boxContext;
    await tester.pumpWidget(MaterialApp(
      home: Stack(children: [
        Positioned(
          top: top,
          left: 0,
          width: 300,
          height: height,
          child: Builder(builder: (c) {
            boxContext = c;
            return const SizedBox.expand();
          }),
        ),
      ]),
    ));
    return boxContext;
  }

  testWidgets('box fully on screen: used as is', (tester) async {
    final context = await pumpBox(tester, top: 100);

    expect(shareOriginOf(context), const Rect.fromLTWH(0, 100, 300, 200));
  });

  testWidgets('box partly below the screen: clipped to the visible part',
      (tester) async {
    final context = await pumpBox(tester, top: screen.height - 50);
    final origin = shareOriginOf(context);

    expect(isAcceptedByIOS(origin), isTrue);
    expect(origin.height, 50);
  });

  testWidgets('box entirely off screen: falls back to the screen centre',
      (tester) async {
    final context = await pumpBox(tester, top: screen.height + 100);
    final origin = shareOriginOf(context);

    expect(isAcceptedByIOS(origin), isTrue);
    expect(origin.center, screen.center);
  });

  testWidgets('zero-sized box: falls back to the screen centre',
      (tester) async {
    final context = await pumpBox(tester, top: 100, height: 0);

    expect(isAcceptedByIOS(shareOriginOf(context)), isTrue);
  });

  testWidgets('unmounted context (shared after an await): no throw',
      (tester) async {
    final context = await pumpBox(tester, top: 100);
    await tester.pumpWidget(const SizedBox());

    expect(isAcceptedByIOS(shareOriginOf(context)), isTrue);
  });
}
