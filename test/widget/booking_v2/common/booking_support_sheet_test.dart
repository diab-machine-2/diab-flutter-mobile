import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/widget/booking_v2/common/booking_support_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  const title = 'Cần hỗ trợ?';
  const zaloRow = 'Nhắn Zalo cho DiaB';
  const failed = 'Không mở được ứng dụng, vui lòng thử lại.';
  final both = BookingConfig(
      supportHotline: '1900 8888', zaloOaUrl: 'https://zalo.me/diab');

  late List<(String, LaunchMode)> launched;
  setUp(() => launched = []);

  Future<void> open(
    WidgetTester tester,
    BookingConfig? config, {
    String? message,
    Future<bool> Function()? answer,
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
              onPressed: () => showBookingSupportSheet(
                context,
                config: config,
                message: message,
                launcher: (uri, mode) {
                  launched.add((uri.toString(), mode));
                  return answer?.call() ?? Future.value(true);
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  // The channels of the benefit screens' support sheet.
  const appHotline = '0931888832';
  const appZalo = 'https://zalo.me/4592543430802584018';

  group('bookingHotline', () {
    test("the server's number first", () {
      expect(bookingHotline(BookingConfig(supportHotline: ' 1900 8888 ')),
          '1900 8888');
    });

    test("the app's number when the server has none", () {
      expect(bookingHotline(null), appHotline);
      expect(bookingHotline(BookingConfig()), appHotline);
      expect(bookingHotline(BookingConfig(supportHotline: '  ')), appHotline);
      expect(bookingHotline(BookingConfig(supportHotline: 'n/a')), appHotline);
    });
  });

  testWidgets('shows both channels on the root navigator, "Đóng" closes',
      (tester) async {
    await open(tester, both);
    expect(find.text(title), findsOneWidget);
    expect(find.text('Cần đổi lịch hoặc hỏi đường? Liên hệ DiaB.'),
        findsOneWidget);
    expect(find.text('Gọi tổng đài 1900 8888'), findsOneWidget);
    expect(find.text(zaloRow), findsOneWidget);
    expect(
      find.descendant(
          of: find.byKey(const Key('nested')), matching: find.text(title)),
      findsNothing,
    );

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
  });

  testWidgets('a custom message replaces the default', (tester) async {
    await open(tester, both, message: 'Đã quá thời hạn đổi lịch.');
    expect(find.text('Đã quá thời hạn đổi lịch.'), findsOneWidget);
    expect(find.textContaining('hỏi đường'), findsNothing);
  });

  testWidgets("no settings from the server: the app's own channels",
      (tester) async {
    await open(tester, null);
    expect(find.text('Gọi tổng đài $appHotline'), findsOneWidget);
    await tester.tap(find.text('Gọi tổng đài $appHotline'));
    await tester.tap(find.text(zaloRow));
    await tester.pumpAndSettle();
    expect(launched, [
      ('tel:$appHotline', LaunchMode.platformDefault),
      (appZalo, LaunchMode.externalApplication),
    ]);
  });

  testWidgets('each channel falls back on its own', (tester) async {
    await open(tester, BookingConfig(supportHotline: '1900 8888'));
    expect(find.text('Gọi tổng đài 1900 8888'), findsOneWidget);
    await tester.tap(find.text(zaloRow));
    await tester.pumpAndSettle();
    expect(launched, [(appZalo, LaunchMode.externalApplication)]);
  });

  for (final url in [
    '',
    ' ',
    'http://zalo.me/x',
    'javascript:alert(1)',
    'zalo',
  ]) {
    testWidgets('an unusable Zalo link "$url" is replaced', (tester) async {
      await open(tester, BookingConfig(zaloOaUrl: url));
      await tester.tap(find.text(zaloRow));
      await tester.pumpAndSettle();
      expect(launched, [(appZalo, LaunchMode.externalApplication)]);
    });
  }

  testWidgets('launches the dialer and Zalo', (tester) async {
    await open(
      tester,
      BookingConfig(
          supportHotline: ' +84 (28) 1900-8888 ',
          zaloOaUrl: 'https://zalo.me/diab'),
    );
    await tester.tap(find.textContaining('Gọi tổng đài'));
    await tester.tap(find.text(zaloRow));
    await tester.pumpAndSettle();
    expect(launched, [
      ('tel:+842819008888', LaunchMode.platformDefault),
      ('https://zalo.me/diab', LaunchMode.externalApplication),
    ]);
    expect(find.text(failed), findsNothing);
  });

  testWidgets('says so when the app cannot be opened', (tester) async {
    await open(tester, both, answer: () async => false);
    await tester.tap(find.text(zaloRow));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    // The toast removes itself.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
  });

  testWidgets('says so when launching throws', (tester) async {
    await open(tester, both,
        answer: () async => throw PlatformException(code: 'NO_ACTIVITY'));
    await tester.tap(find.textContaining('Gọi tổng đài'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('fits a small screen at 1.5x', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await open(
      tester,
      both,
      message: List.filled(20, 'Vui lòng gọi tổng đài.').join(' '),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Đóng'));
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
  });
}
