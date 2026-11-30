import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/chc/chc_booking_page.dart';

// Không mock được InAppWebView trong flutter_test: widget này là platform view
// (cần InAppWebViewPlatform.instance của Android/iOS), nên nút back trong
// web-view, link ngoài và lớp lỗi "Thử lại" (gắn với callback của controller)
// chưa test được ở mức widget; logic quyết định link ngoài được test ở
// chc_link_test.dart (decideNavigation). Ở đây test nhánh không cần WebView.
void main() {
  testWidgets('route không kèm link hợp lệ: trang trống, không có WebView',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ChcBookingPage.invalid()));
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
