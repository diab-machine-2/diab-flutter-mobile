import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/modal/notification/notification_list_model.dart';
import 'package:medical/src/widget/notification/notification_row_parts.dart';

void main() {
  NotificationListModel model(Map<String, dynamic> more) =>
      NotificationListModel.fromJson({
        'title': 'Lịch hẹn đã được xác nhận',
        'topic': 'Đặt khám',
        'body': '13:30, Thứ Năm 16/07/2026\nKhám trực tuyến',
        ...more,
      });

  test('ID-46: an appointment row shows its time and place', () {
    expect(
        NotificationRowText.textOf(
            model({'type': 'booking', 'appointmentId': 'a1'})),
        '13:30, Thứ Năm 16/07/2026<br>Khám trực tuyến');
  });

  test('without a body, or for other notifications: the topic as before', () {
    expect(
        NotificationRowText.textOf(
            model({'type': 'booking', 'appointmentId': 'a1', 'body': ''})),
        'Đặt khám');
    expect(NotificationRowText.textOf(model({})), 'Đặt khám');
  });
}
