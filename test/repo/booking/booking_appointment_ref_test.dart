import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/modal/notification/notification_list_model.dart';
import 'package:medical/src/modal/notification/notification_model.dart';
import 'package:medical/src/repo/booking/booking_appointment_ref.dart';

void main() {
  const id = '644c90e1-cceb-429e-9a72-3b1be412a72b';

  test('a booking push carries its appointment (BE doc 25/12)', () {
    final data = NotificationData.fromJson({
      'type': 'booking',
      'event': 'doctor_opened',
      'appointmentId': id,
      'communicationId': 'c-1',
      'notificationId': 'n-1',
      'notificationType': '1',
      'click_action': 'FLUTTER_NOTIFICATION_CLICK',
    });
    expect(data.bookingAppointmentId, id);
    expect(data.communicationId, 'c-1');
    expect(data.notificationId, 'n-1');
  });

  test('other pushes are untouched, even with an appointmentId', () {
    expect(
        NotificationData.fromJson({'notificationType': '1'})
            .bookingAppointmentId,
        isNull);
    expect(
        NotificationData.fromJson({'type': 'bcb', 'appointmentId': id})
            .bookingAppointmentId,
        isNull);
    expect(
        NotificationData.fromJson({'type': 'booking', 'appointmentId': ''})
            .bookingAppointmentId,
        isNull);
  });

  test('a list item: with the new fields, and as the server sends it today',
      () {
    final item = {
      'id': 'c-1',
      'notificationId': 'n-1',
      'title': 'Bác sĩ đã vào phòng',
      'body': '',
      'topic': 'Đặt khám',
      'notificationType': 1,
    };
    expect(NotificationListModel.fromJson(item).bookingAppointmentId, isNull);
    expect(
        NotificationListModel.fromJson(
                {...item, 'type': 'booking', 'appointmentId': id})
            .bookingAppointmentId,
        id);
  });

  test('a link: only one that was tapped, with an id', () {
    const link = {
      '+clicked_branch_link': true,
      '~feature': 'booking_detail',
      r'$appointmentId': id,
      r'$canonical_identifier': 'appointment/$id',
    };
    expect(bookingAppointmentIdOfLink(link), id);
    expect(
        bookingAppointmentIdOfLink({...link, '+clicked_branch_link': false}),
        isNull);
    expect(bookingAppointmentIdOfLink({...link, r'$appointmentId': ' '}),
        isNull);
    expect(
        bookingAppointmentIdOfLink(
            {'+clicked_branch_link': true, r'$webinarId': 'w'}),
        isNull);
  });
}
