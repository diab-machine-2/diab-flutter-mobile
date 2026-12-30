import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/common/booking_button.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/reason/booking_photo_source.dart';
import 'package:medical/src/widget/booking_v2/reason/booking_reason_page.dart';

import '../../../helpers/localized_app.dart';

void main() {
  setUpAll(initTestLocalization);

  late BookingFlowCubit flow;
  late List<String> pushed;
  late List<(BookingPhotoSource, int)> picks;

  Future<void> pumpPage(
    WidgetTester tester, {
    BookingMode mode = BookingMode.offline,
    String reason = 'optional',
    String note = '',
    List<BookingPhoto> photos = const [],
    BookingPhotoPicker? picker,
    TransitionBuilder? builder,
  }) async {
    pushed = [];
    picks = [];
    final repository = BookingRepository(
      source: BookingMockSource(latency: Duration.zero),
      disk: MemoryBookingDiskCache(),
    );
    await repository.bootstrap();
    flow = BookingFlowCubit(
      repository,
      initial: BookingFlowState(
        mode: mode,
        specialty: BookingSpecialty(
          id: 'sp',
          symptomSuggestions: const ['Đau mỏi cơ khớp', 'Khó vận động'],
        ),
        clinic: BookingClinic(id: 'cl', name: 'TT Cân nặng'),
        branch: BookingBranch(id: 'br', name: 'Quận 2 – DiaB Bình Trưng'),
        doctor: BookingDoctor(id: 'dr', displayName: 'BS. Nguyễn Thu Hà'),
        slot: BookingSlot(
          startAt: '2027-01-07T13:30:00+07:00',
          endAt: '2027-01-07T14:00:00+07:00',
          available: true,
        ),
        note: note,
        photos: photos,
        flow: BookingFlow(
          reason: reason,
          steps: const ['need', 'clinic', 'time', 'reason', 'review'],
        ),
      ),
    );
    addTearDown(flow.close);
    await pumpLocalized(
      tester,
      builder: builder,
      home: BlocProvider.value(
        value: flow,
        child: Navigator(
          onGenerateInitialRoutes: (_, __) => [
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: 'reason'),
              builder: (_) => BookingReasonPage(
                photoPicker: picker ??
                    (source, limit) async {
                      picks.add((source, limit));
                      return const [];
                    },
              ),
            ),
          ],
          onGenerateRoute: (settings) {
            pushed.add(settings.name!);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => Scaffold(body: Text('step ${settings.name}')),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  BookingButton button(WidgetTester tester) =>
      tester.widget(find.byType(BookingButton));

  Future<void> settleSheet(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('offline: branch, time and doctor on top; empty note is fine',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('Quận 2 – DiaB Bình Trưng'), findsOneWidget);
    expect(find.text('13:30 – 14:00 · Thứ Năm, 07/01/2027'), findsOneWidget);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(find.text('Không bắt buộc. Để bác sĩ chuẩn bị trước.'),
        findsOneWidget);
    expect(find.text('0/250'), findsOneWidget);
    expect(find.text('Hình ảnh · 0/5'), findsOneWidget);

    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(pushed, ['review']);
  });

  // ID-57: the pill cut the title on phones; Figma HF4 has none.
  testWidgets('no "Hỗ trợ" next to the title', (tester) async {
    await pumpPage(tester);
    expect(find.text('Lý do khám & triệu chứng'), findsOneWidget);
    expect(find.text('Hỗ trợ'), findsNothing);
  });

  testWidgets('online: the doctor is the title', (tester) async {
    await pumpPage(tester, mode: BookingMode.online);
    expect(find.text('BS. Nguyễn Thu Hà'), findsOneWidget);
    expect(find.text('Quận 2 – DiaB Bình Trưng'), findsNothing);
  });

  testWidgets('a required reason holds the button until something is typed',
      (tester) async {
    await pumpPage(tester, reason: 'required');
    expect(
        find.text('Bắt buộc. Để bác sĩ chuẩn bị trước.'), findsOneWidget);
    expect(button(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Đau gối');
    await tester.pump();
    expect(flow.state.note, 'Đau gối');
    expect(button(tester).onPressed, isNotNull);
  });

  testWidgets('4g: 250 characters at most, and it says so', (tester) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField), 'đ' * 300);
    await tester.pump();
    expect(flow.state.note.length, 250);
    expect(find.text('250/250'), findsOneWidget);
    expect(find.text('Đã đủ 250 ký tự'), findsOneWidget);
  });

  testWidgets('a suggestion goes into the note and out again', (tester) async {
    await pumpPage(tester, note: 'Đau gối');
    await tester.ensureVisible(find.text('Khó vận động'));
    await tester.pump();
    await tester.tap(find.text('Khó vận động'));
    await tester.pump();
    expect(flow.state.note, 'Đau gối, Khó vận động');
    expect(find.text('Đau gối, Khó vận động'), findsOneWidget);
    await tester.tap(find.text('Khó vận động'));
    await tester.pump();
    expect(flow.state.note, 'Đau gối');
  });

  testWidgets('4c: camera or library, with the room left', (tester) async {
    await pumpPage(tester, photos: const [
      BookingPhoto(
          id: 1, path: 'none', status: BookingPhotoStatus.done, url: 'u'),
    ]);
    await tester.ensureVisible(find.text('Thêm ảnh'));
    await tester.pump();
    await tester.tap(find.text('Thêm ảnh'));
    await settleSheet(tester);
    expect(find.text('Chụp ảnh'), findsOneWidget);
    await tester.tap(find.text('Chọn từ thư viện'));
    await settleSheet(tester);
    expect(picks, [(BookingPhotoSource.library, 4)]);
  });

  testWidgets('4d: a refused camera explains how to allow it', (tester) async {
    await pumpPage(tester,
        picker: (_, __) =>
            throw PlatformException(code: 'camera_access_denied'));
    await tester.ensureVisible(find.text('Thêm ảnh'));
    await tester.pump();
    await tester.tap(find.text('Thêm ảnh'));
    await settleSheet(tester);
    await tester.tap(find.text('Chụp ảnh'));
    await settleSheet(tester);
    await settleSheet(tester);
    expect(find.text('Chưa có quyền dùng camera'), findsOneWidget);
    expect(find.text('Mở cài đặt'), findsOneWidget);
  });

  testWidgets('4e: progress, a failed and a too large photo', (tester) async {
    await pumpPage(tester, photos: const [
      BookingPhoto(id: 1, path: 'none', progress: 0.62),
      BookingPhoto(
          id: 2, path: 'none', status: BookingPhotoStatus.done, url: 'u'),
      BookingPhoto(id: 3, path: 'none', status: BookingPhotoStatus.tooLarge),
      BookingPhoto(id: 4, path: 'none', status: BookingPhotoStatus.failed),
    ]);
    expect(find.text('62%'), findsOneWidget);
    expect(find.text('Hình ảnh · 2/5'), findsOneWidget);
    expect(find.text('Ảnh thứ 3 vượt 10 MB. Chọn ảnh khác.'), findsOneWidget);
    expect(find.text('Ảnh thứ 4 chưa tải lên được. Bấm vào ảnh để thử lại.'),
        findsOneWidget);
    // Nothing is left behind: the button waits for the upload.
    expect(button(tester).loading, isTrue);

    final remove = find.bySemanticsLabel('Xoá ảnh 3');
    await tester.ensureVisible(remove);
    await tester.pump();
    await tester.tap(remove);
    await tester.pump();
    expect(flow.state.photos.map((p) => p.id), [1, 2, 4]);
  });

  testWidgets('4f: the viewer deletes the photo shown', (tester) async {
    await pumpPage(tester, photos: const [
      BookingPhoto(
          id: 1, path: 'none', status: BookingPhotoStatus.done, url: 'a'),
      BookingPhoto(
          id: 2, path: 'none', status: BookingPhotoStatus.done, url: 'b'),
    ]);
    final second = find.bySemanticsLabel('Xem ảnh 2');
    await tester.ensureVisible(second);
    await tester.pump();
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Xoá'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    await tester.tap(find.byTooltip('Xoá'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsNothing);
    expect(flow.state.photos, isEmpty);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPage(
      tester,
      note: 'Đau gối',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
