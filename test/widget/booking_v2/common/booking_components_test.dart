import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/common/booking_card.dart';
import 'package:medical/src/widget/booking_v2/common/booking_scaffold.dart';
import 'package:medical/src/widget/booking_v2/common/booking_skeleton.dart';
import 'package:medical/src/widget/booking_v2/common/booking_state_views.dart';
import 'package:medical/src/widget/booking_v2/common/booking_status_chip.dart';

import '../../../helpers/localized_app.dart';

const _offline = BookingFailure(kind: BookingFailureKind.network);
const _server = BookingFailure(
  kind: BookingFailureKind.business,
  statusCode: 400,
  code: 'booking_something_new',
  serverMessage: 'Phòng khám tạm ngưng nhận lịch',
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  TransitionBuilder? builder,
}) =>
    pumpLocalized(
      tester,
      builder: builder,
      home: Scaffold(body: Center(child: child)),
    );

void _useSmallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _largeText(BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.5)),
      child: child!,
    );

Color _blockColor(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(find
      .descendant(
        of: find.byType(BookingSkeleton).first,
        matching: find.byType(DecoratedBox),
      )
      .first);
  return (box.decoration as BoxDecoration).color!;
}

void main() {
  setUpAll(initTestLocalization);

  group('BookingButton', () {
    testWidgets('enabled: fires on tap, 44 high, full width', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        SizedBox(
          width: 300,
          child: BookingButton(label: 'Đặt lịch', onPressed: () => taps++),
        ),
      );

      await tester.tap(find.byType(BookingButton));
      expect(taps, 1);
      expect(tester.getSize(find.byType(BookingButton)), const Size(300, 44));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.getSemantics(find.byType(BookingButton)),
        matchesSemantics(
          label: 'Đặt lịch',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
    });

    testWidgets('disabled: grey and announced as disabled', (tester) async {
      await _pump(tester, const BookingButton(label: 'Đặt lịch'));

      expect(tester.widget<Text>(find.text('Đặt lịch')).style?.color,
          R.color.bookingDisabledText);
      expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNull);
      expect(
        tester.getSemantics(find.byType(BookingButton)),
        matchesSemantics(
          label: 'Đặt lịch',
          isButton: true,
          hasEnabledState: true,
        ),
      );
    });

    testWidgets('loading: spinner shown, tap ignored', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        BookingButton(
          label: 'Đang đặt lịch',
          loading: true,
          onPressed: () => taps++,
        ),
      );

      await tester.tap(find.byType(BookingButton));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getCenter(find.byType(CircularProgressIndicator)).dx,
        lessThan(tester.getTopLeft(find.text('Đang đặt lịch')).dx),
      );
    });

    testWidgets('in a Row: hugs its label, or fills an Expanded',
        (tester) async {
      await _pump(
        tester,
        Row(
          children: [
            BookingButton(
              label: 'Huỷ lịch',
              variant: BookingButtonVariant.outlineDanger,
              onPressed: () {},
            ),
            Expanded(child: BookingButton(label: 'Đổi lịch', onPressed: () {})),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BookingButton).first).width,
          lessThan(tester.getSize(find.byType(BookingButton).last).width));
      expect(tester.widget<Text>(find.text('Huỷ lịch')).style?.color,
          R.color.attentionText);
    });
  });

  group('BookingScaffold', () {
    testWidgets('no support pill without onSupport; onBack fires',
        (tester) async {
      var backs = 0;
      await pumpLocalized(
        tester,
        home: BookingScaffold(
          title: 'Phòng khám',
          onBack: () => backs++,
          body: const SizedBox(),
        ),
      );

      expect(find.text('Phòng khám'), findsOneWidget);
      expect(find.text('Hỗ trợ'), findsNothing);
      expect(find.byType(BookingBottomBar), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back));
      expect(backs, 1);
      final context = tester.element(find.byType(BookingScaffold));
      expect(
        find.byTooltip(MaterialLocalizations.of(context).backButtonTooltip),
        findsOneWidget,
      );
    });

    testWidgets('support pill fires; bottom is wrapped in the bar',
        (tester) async {
      var supports = 0;
      await pumpLocalized(
        tester,
        home: BookingScaffold(
          title: 'Lịch hẹn',
          onBack: () {},
          onSupport: () => supports++,
          body: const SizedBox(),
          bottom: const BookingButton(label: 'Đặt lịch mới'),
        ),
      );

      await tester.tap(find.text('Hỗ trợ'));
      expect(supports, 1);
      expect(
        find.descendant(
          of: find.byType(BookingBottomBar),
          matching: find.text('Đặt lịch mới'),
        ),
        findsOneWidget,
      );
      // 44 button + 8 above and below, not stretched over the page.
      expect(tester.getSize(find.byType(BookingBottomBar)).height, 60);
    });
  });

  group('BookingCard', () {
    testWidgets('taps, and selecting keeps its size', (tester) async {
      var taps = 0;
      Widget card(bool selected) => BookingCard(
            selected: selected,
            onTap: () => taps++,
            child: const SizedBox(width: 100, height: 40),
          );
      await _pump(tester, card(false));
      final size = tester.getSize(find.byType(BookingCard));
      await tester.tap(find.byType(BookingCard));
      expect(taps, 1);

      await _pump(tester, card(true));
      expect(tester.getSize(find.byType(BookingCard)), size);
    });
  });

  group('BookingStatusChip', () {
    const labels = {
      BookingAppointmentStatus.waitingPayment: 'Chờ thanh toán',
      BookingAppointmentStatus.waitingConfirm: 'Chờ xác nhận',
      BookingAppointmentStatus.waitingDoctor: 'Đã xác nhận',
      BookingAppointmentStatus.confirmed: 'Đã xác nhận',
      BookingAppointmentStatus.inProgress: 'Đang khám',
      BookingAppointmentStatus.completed: 'Đã khám',
      BookingAppointmentStatus.noShow: 'Đã bỏ lỡ',
      BookingAppointmentStatus.cancelled: 'Đã huỷ',
      BookingAppointmentStatus.refundPending: 'Đã huỷ',
      BookingAppointmentStatus.refunded: 'Đã huỷ',
      BookingAppointmentStatus.unknown: 'Trạng thái mới',
    };

    testWidgets('without a server label the app names every known status',
        (tester) async {
      expect(labels.keys, unorderedEquals(BookingAppointmentStatus.values));
      await _pump(
        tester,
        Column(
          children: [
            for (final status in BookingAppointmentStatus.values)
              BookingStatusChip(
                status: status,
                serverLabel: status == BookingAppointmentStatus.unknown
                    ? 'Trạng thái mới'
                    : null,
              ),
          ],
        ),
      );

      for (final MapEntry(key: status, value: label) in labels.entries) {
        final text = find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is BookingStatusChip && w.status == status),
          matching: find.text(label),
        );
        expect(text, findsOneWidget, reason: '$status');
        expect(tester.widget<Text>(text).style?.color, status.textColor);
      }
    });

    testWidgets('Vietnamese shows the server label, English the app one',
        (tester) async {
      const chip = BookingStatusChip(
        status: BookingAppointmentStatus.refundPending,
        serverLabel: 'Đã huỷ (server)',
      );
      await _pump(tester, chip);
      expect(find.text('Đã huỷ (server)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpLocalized(
        tester,
        locale: const Locale('en'),
        home: const Scaffold(body: Center(child: chip)),
      );
      expect(find.text('Cancelled'), findsOneWidget);
    });

    testWidgets("ID-61: no doctor yet is confirmed, as on the portal",
        (tester) async {
      await _pump(
        tester,
        const BookingStatusChip(
          status: BookingAppointmentStatus.waitingDoctor,
          serverLabel: 'Chờ xếp bác sĩ',
        ),
      );
      final label = tester.widget<Text>(find.text('Đã xác nhận'));
      expect(label.style?.color, R.color.bookingStatusSuccessText);
    });

    testWidgets('unknown without a server label shows nothing', (tester) async {
      await _pump(
        tester,
        const BookingStatusChip(status: BookingAppointmentStatus.unknown),
      );
      expect(find.byType(Text), findsNothing);
      expect(tester.getSize(find.byType(BookingStatusChip)), Size.zero);
    });
  });

  group('BookingErrorView', () {
    testWidgets('offline: wifi icon, network message, retry fires',
        (tester) async {
      var retries = 0;
      await _pump(
        tester,
        BookingErrorView(failure: _offline, onRetry: () => retries++),
      );

      expect(find.text('Chưa tải được dữ liệu'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(
          find.text(R.string.error_no_network_connection.tr()), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      expect(retries, 1);
    });

    testWidgets('server message; no retry button without onRetry',
        (tester) async {
      await _pump(tester, const BookingErrorView(failure: _server));

      expect(find.text('Phòng khám tạm ngưng nhận lịch'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsNothing);
      expect(find.byType(BookingButton), findsNothing);
    });

    testWidgets('works inside a ListView and a SliverFillRemaining',
        (tester) async {
      await _pump(
        tester,
        ListView(children: [
          BookingErrorView(failure: _offline, onRetry: () {}),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Thử lại'), findsOneWidget);

      await _pump(
        tester,
        CustomScrollView(slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: BookingErrorView(failure: _offline, onRetry: () {}),
          ),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Thử lại'), findsOneWidget);
    });
  });

  testWidgets('BookingEmptyView and BookingErrorBanner show their text',
      (tester) async {
    await _pump(
      tester,
      const Column(children: [
        BookingErrorBanner(message: 'Không thể đặt lịch.'),
        Expanded(
          child: BookingEmptyView(
            icon: Icons.event,
            title: 'Chưa có lịch hẹn',
            message: 'Đặt lịch khám',
          ),
        ),
      ]),
    );

    expect(find.text('Không thể đặt lịch.'), findsOneWidget);
    expect(find.text('Chưa có lịch hẹn'), findsOneWidget);
    expect(find.text('Đặt lịch khám'), findsOneWidget);
    expect(find.byIcon(Icons.event), findsOneWidget);
  });

  group('BookingSkeleton', () {
    testWidgets('pulses inside a group and disposes cleanly', (tester) async {
      await _pump(
        tester,
        const BookingSkeletonGroup(child: BookingCardSkeleton(rows: 3)),
      );
      expect(find.byType(BookingSkeleton), findsNWidgets(7));
      expect(find.bySemanticsLabel('Đang tải'), findsOneWidget);

      final before = _blockColor(tester);
      await tester.pump(const Duration(milliseconds: 450));
      expect(_blockColor(tester), isNot(before));
      expect(tester.binding.transientCallbackCount, 1);

      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('static when animations are disabled', (tester) async {
      await _pump(
        tester,
        const BookingSkeletonGroup(child: BookingCardSkeleton()),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
      );
      await tester.pump(const Duration(milliseconds: 450));
      expect(_blockColor(tester), R.color.bookingSkeleton);
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('320x568 with text scaled 1.5', () {
    testWidgets('a full page of components does not overflow', (tester) async {
      _useSmallPhone(tester);
      await pumpLocalized(
        tester,
        builder: _largeText,
        home: BookingScaffold(
          title: 'Lý do khám & triệu chứng',
          onBack: () {},
          onSupport: () {},
          bottom: Row(children: [
            BookingButton(
              label: 'Huỷ lịch',
              variant: BookingButtonVariant.outlineDanger,
              onPressed: () {},
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BookingButton(
                label: 'Chọn 13:30, T5 16/07/2026',
                loading: true,
                onPressed: () {},
              ),
            ),
          ]),
          body: const SingleChildScrollView(
              child: Column(children: [
            BookingErrorBanner(
              message: 'Không thể đặt lịch. Kiểm tra kết nối và thử lại.',
            ),
            BookingCard(
              child: Row(children: [
                Text('10:30 – 11:00'),
                SizedBox(width: 8),
                Flexible(
                  child: BookingStatusChip(
                    status: BookingAppointmentStatus.refundPending,
                  ),
                ),
              ]),
            ),
            BookingSkeletonGroup(child: BookingCardSkeleton()),
          ])),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(BookingCardSkeleton), findsOneWidget);
    });

    testWidgets('error view scrolls when the height is too small',
        (tester) async {
      _useSmallPhone(tester);
      var retries = 0;
      await _pump(
        tester,
        SizedBox(
          height: 200,
          child: BookingErrorView(failure: _server, onRetry: () => retries++),
        ),
        builder: _largeText,
      );
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Thử lại'));
      await tester.pump();
      await tester.tap(find.text('Thử lại'));
      expect(retries, 1);
    });
  });
}
