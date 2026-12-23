@Tags(['regression'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:medical/src/widget/helper/show_message.dart';

// Crashlytics A5 (FToast._showOverlay: "Overlay is null"): FToast is a
// singleton that queues a toast shown while another is visible and keeps only
// the latest context. When the visible toast's Timer ended, it showed the
// queued one with that stored context; if its screen had been popped in the
// meantime, Overlay.of() failed inside the Timer, outside the try/catch in
// Message.showToastMessage.

void main() {
  // FToast is a process-wide singleton: start each test with no toast.
  setUp(() => FToast().removeQueuedCustomToasts());

  testWidgets('second toast from a screen that is popped before it shows',
      (tester) async {
    final nav = GlobalKey<NavigatorState>();
    late BuildContext homeContext;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: Builder(builder: (c) {
        homeContext = c;
        return const Scaffold(body: Text('home'));
      }),
    ));

    Message.showToastMessage(homeContext, 'first');
    await tester.pump();

    late BuildContext detailContext;
    nav.currentState!.push(MaterialPageRoute<void>(builder: (c) {
      detailContext = c;
      return const Scaffold(body: Text('detail'));
    }));
    await tester.pumpAndSettle();

    Message.showToastMessage(detailContext, 'second');
    await tester.pump();

    nav.currentState!.pop();
    await tester.pumpAndSettle();

    // The first toast's timers end; the queued one must not use the dead
    // context.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a new toast replaces the visible one', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        context = c;
        return const Scaffold(body: SizedBox());
      }),
    ));

    Message.showToastMessage(context, 'first');
    await tester.pump();
    await tester.pump(); // the toast is inserted after the frame
    expect(find.text('first'), findsOneWidget);

    Message.showToastMessage(context, 'second');
    await tester.pump();
    await tester.pump(); // the toast is inserted after the frame

    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
