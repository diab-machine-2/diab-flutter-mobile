import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/modal/notification/notification_list_model.dart';
import 'package:medical/src/widgets/network_image_widget.dart';

/// Round picture of a notification row. Appointments come without one: they
/// show DiaB's logo (HF8).
class NotificationRowIcon extends StatelessWidget {
  const NotificationRowIcon(this.model, {super.key});

  final NotificationListModel model;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: model.bookingAppointmentId != null &&
                (model.imageUrl ?? '').isEmpty
            ? Image.asset(R.drawable.logo_diab,
                width: 40, height: 40, fit: BoxFit.cover)
            : NetWorkImageWidget(
                imageUrl: model.imageUrl, width: 40, height: 40),
      );
}

/// Text under a notification row's title.
class NotificationRowText extends StatelessWidget {
  const NotificationRowText(this.model, {super.key});

  final NotificationListModel model;

  /// An appointment says when and where in its body; its topic is only a
  /// category ("Đặt khám").
  static String textOf(NotificationListModel model) {
    final body = (model.body ?? '').trim();
    return model.bookingAppointmentId != null && body.isNotEmpty
        ? body.replaceAll('\n', '<br>')
        : model.topic ?? '';
  }

  @override
  Widget build(BuildContext context) => Html(data: textOf(model));
}
