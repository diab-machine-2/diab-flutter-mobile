/// The appointment a push or a notification list item is about
/// (`type: booking` + `appointmentId`), or null for any other kind.
String? bookingAppointmentIdOfNotification({Object? type, Object? id}) =>
    type == 'booking' ? _nonEmpty(id) : null;

/// The appointment of a Branch link (`$appointmentId`, the server's
/// `detailLink`), or null for any other link.
String? bookingAppointmentIdOfLink(Map<dynamic, dynamic> data) =>
    data['+clicked_branch_link'] == true
        ? _nonEmpty(data[r'$appointmentId'])
        : null;

String? _nonEmpty(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}
