@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/tabbar/page_jumper.dart';

import '../../helpers/firebase_test_mocks.dart';

// Crashlytics A6 (PageController.jumpToPage, "Bad state: No element"):
// TabbarController switched tabs with pageController!.jumpToPage(...) even
// when a deep link or notification asked for it before the PageView was
// attached (before the first frame).

void main() {
  setUpAll(setUpFirebaseMocks);

  Widget pages(PageController controller) => MaterialApp(
        home: PageView(
          controller: controller,
          children: List.generate(4, (i) => Text('page $i')),
        ),
      );

  testWidgets('old call: jumpToPage before the PageView is attached throws',
      (tester) async {
    final controller = PageController();
    expect(() => controller.jumpToPage(2), throwsA(anything));
  });

  testWidgets('jump requested before the first frame happens after it',
      (tester) async {
    final controller = PageController();
    final jumps = <(int, bool)>[];
    final jumper = PageJumper(controller,
        isMounted: () => true,
        onJumped: (i, {required deferred}) => jumps.add((i, deferred)));

    jumper.jumpTo(2);
    await tester.pumpWidget(pages(controller));

    expect(tester.takeException(), isNull);
    expect(controller.page, 2);
    expect(jumps, [(2, true)]);
  });

  testWidgets('several early requests: only the latest is applied, once',
      (tester) async {
    final controller = PageController();
    final jumps = <(int, bool)>[];
    final jumper = PageJumper(controller,
        isMounted: () => true,
        onJumped: (i, {required deferred}) => jumps.add((i, deferred)));

    jumper.jumpTo(1);
    jumper.jumpTo(3);
    await tester.pumpWidget(pages(controller));
    await tester.pump();

    expect(controller.page, 3);
    expect(jumps, [(3, true)]);
  });

  testWidgets('attached: jumps at once', (tester) async {
    final controller = PageController();
    final jumps = <(int, bool)>[];
    await tester.pumpWidget(pages(controller));
    PageJumper(controller,
            isMounted: () => true,
            onJumped: (i, {required deferred}) => jumps.add((i, deferred)))
        .jumpTo(1);

    expect(controller.page, 1);
    expect(jumps, [(1, false)]);
  });

  testWidgets('owner gone before the frame: nothing happens', (tester) async {
    final controller = PageController();
    var jumped = false;
    PageJumper(controller,
            isMounted: () => false,
            onJumped: (_, {required deferred}) => jumped = true)
        .jumpTo(2);
    await tester.pumpWidget(pages(controller));

    expect(tester.takeException(), isNull);
    expect(jumped, isFalse);
  });

  testWidgets('PageView never attached: dropped without throwing',
      (tester) async {
    final controller = PageController();
    var jumped = false;
    PageJumper(controller,
            isMounted: () => true,
            onJumped: (_, {required deferred}) => jumped = true)
        .jumpTo(2);
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
    expect(jumped, isFalse);
  });
}
