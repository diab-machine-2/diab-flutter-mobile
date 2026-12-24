import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/common/booking_dialog.dart';

import '../../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  late List<bool> results;
  setUp(() => results = []);

  /// Opens the dialog from a page inside a nested Navigator, like the flow.
  Future<void> open(
    WidgetTester tester, {
    String title = 'Huỷ lịch hẹn?',
    String? message = 'Giờ khám 13:30 sẽ được trả lại.',
    String? cancelLabel = 'Giữ lịch',
    bool destructive = true,
    bool barrierDismissible = true,
    TransitionBuilder? builder,
  }) async {
    await pumpLocalized(
      tester,
      builder: builder,
      home: Navigator(
        key: const Key('nested'),
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => results.add(await showBookingConfirmDialog(
                context,
                title: title,
                message: message,
                confirmLabel: 'Huỷ lịch',
                cancelLabel: cancelLabel,
                destructive: destructive,
                barrierDismissible: barrierDismissible,
              )),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  BookingButton button(WidgetTester tester, String label) =>
      tester.widget<BookingButton>(find.widgetWithText(BookingButton, label));

  testWidgets('confirm returns true', (tester) async {
    await open(tester);
    expect(find.text('Huỷ lịch hẹn?'), findsOneWidget);
    expect(find.text('Giờ khám 13:30 sẽ được trả lại.'), findsOneWidget);

    await tester.tap(find.text('Huỷ lịch'));
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('cancel returns false', (tester) async {
    await open(tester);
    await tester.tap(find.text('Giữ lịch'));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('a tap outside returns false', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(results, [false]);
  });

  testWidgets('a tap outside is ignored when not dismissible', (tester) async {
    await open(tester, barrierDismissible: false);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(results, isEmpty);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('two equal buttons: cancel left, danger confirm right',
      (tester) async {
    await open(tester);
    expect(button(tester, 'Giữ lịch').variant, BookingButtonVariant.outline);
    expect(button(tester, 'Huỷ lịch').variant, BookingButtonVariant.danger);

    final cancel =
        tester.getRect(find.widgetWithText(BookingButton, 'Giữ lịch'));
    final confirm =
        tester.getRect(find.widgetWithText(BookingButton, 'Huỷ lịch'));
    expect(cancel.width, confirm.width);
    expect(cancel.right, lessThan(confirm.left));
  });

  testWidgets('without cancelLabel: one full-width primary button',
      (tester) async {
    await open(tester, cancelLabel: null, destructive: false);
    expect(find.byType(BookingButton), findsOneWidget);
    expect(button(tester, 'Huỷ lịch').variant, BookingButtonVariant.primary);
    expect(
      tester.getSize(find.byType(BookingButton)).width,
      tester.getSize(find.byType(SingleChildScrollView)).width,
    );

    await tester.tap(find.byType(BookingButton));
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('opens on the root navigator', (tester) async {
    await open(tester);
    expect(
      find.descendant(
          of: find.byKey(const Key('nested')), matching: find.byType(Dialog)),
      findsNothing,
    );
  });

  testWidgets('long text on a small screen at 1.5x scrolls, buttons stay',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await open(
      tester,
      message: List.filled(40, 'Giờ khám sẽ được trả lại.').join(' '),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    );
    expect(tester.takeException(), isNull);
    final scrollable = tester.state<ScrollableState>(find.descendant(
        of: find.byType(Dialog), matching: find.byType(Scrollable)));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.tap(find.text('Giữ lịch'));
    await tester.pumpAndSettle();
    expect(results, [false]);
  });
}
