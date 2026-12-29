import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:permission_handler/permission_handler.dart';

import '../common/booking_button.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_support_sheet.dart';
import 'booking_device_check_cubit.dart';

/// "Kiểm tra camera & mic" under an online clinic (HF5, HF9). Opens VK3.
class BookingDeviceCheckLink extends StatelessWidget {
  const BookingDeviceCheckLink({super.key, required this.config});

  final BookingConfig? config;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
                builder: (_) => BookingDeviceCheckPage(config: config)),
          ),
          style: TextButton.styleFrom(
            foregroundColor: R.color.accentColor,
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            R.string.booking_device_check.tr(),
            style: R.style.boldSmallStyle.copyWith(color: R.color.accentColor),
          ),
        ),
      );
}

/// VK3: what the front camera sees, and whether the camera and the microphone
/// can be used.
class BookingDeviceCheckPage extends StatelessWidget {
  const BookingDeviceCheckPage({
    super.key,
    required this.config,
    this.devices = const BookingDevices(),
  });

  final BookingConfig? config;
  final BookingDevices devices;

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => BookingDeviceCheckCubit(devices)..check(),
        child: _DeviceCheckView(config: config),
      );
}

class _DeviceCheckView extends StatefulWidget {
  const _DeviceCheckView({required this.config});

  final BookingConfig? config;

  @override
  State<_DeviceCheckView> createState() => _DeviceCheckViewState();
}

class _DeviceCheckViewState extends State<_DeviceCheckView> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Hidden, not inactive: the system's permission question makes the app
    // inactive too.
    final cubit = context.read<BookingDeviceCheckCubit>();
    _lifecycle = AppLifecycleListener(
      onHide: cubit.pause,
      onShow: () => cubit.check(ask: false),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingDeviceCheckCubit>().state;
    final checked = state is BookingDeviceChecked ? state : null;
    return BookingScaffold(
      title: R.string.booking_device_check.tr(),
      backgroundColor: R.color.white,
      onBack: () => Navigator.of(context).pop(),
      onSupport: () => showBookingSupportSheet(context,
          config: widget.config,
          message: R.string.booking_support_message_online.tr()),
      bottom: BookingButton(
        label: R.string.booking_device_done.tr(),
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 320,
              color: R.color.backgroundColorNew,
              child: checked?.preview?.view ??
                  _NoPreview(checking: checked == null),
            ),
          ),
          const SizedBox(height: 12),
          _DeviceCard(
            title: R.string.booking_device_camera.tr(),
            status: checked?.camera,
          ),
          const SizedBox(height: 12),
          _DeviceCard(
            title: R.string.booking_device_microphone.tr(),
            status: checked?.microphone,
          ),
        ],
      ),
    );
  }
}

class _NoPreview extends StatelessWidget {
  const _NoPreview({required this.checking});

  final bool checking;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (checking)
            SizedBox.square(
              dimension: 32,
              child: CircularProgressIndicator(
                  strokeWidth: 3, color: R.color.accentColor),
            )
          else
            Icon(Icons.person_outline, size: 64, color: R.color.accentColor),
          const SizedBox(height: 8),
          Text(
            R.string.booking_device_preview.tr(),
            style: R.style.smallTextStyle.neutral3,
          ),
        ],
      );
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.title, required this.status});

  final String title;

  /// Null while it is being checked.
  final BookingDeviceStatus? status;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final ready = status == null || status == BookingDeviceStatus.ready;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: ready ? R.color.backgroundColorNew : R.color.color0xffFDE9E9,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: R.style.boldLargeStyle),
                  const SizedBox(height: 2),
                  Text(
                    switch (status) {
                      null => R.string.booking_device_checking.tr(),
                      BookingDeviceStatus.ready =>
                        R.string.booking_device_ready.tr(),
                      BookingDeviceStatus.denied =>
                        R.string.booking_device_denied.tr(),
                      BookingDeviceStatus.unavailable =>
                        R.string.booking_device_unavailable.tr(),
                    },
                    style: R.style.smallTextStyle.copyWith(
                        color: ready
                            ? R.color.accentColor
                            : R.color.attentionText),
                  ),
                ],
              ),
            ),
            if (status == BookingDeviceStatus.denied)
              TextButton(
                onPressed: openAppSettings,
                child: Text(
                  R.string.open_settings.tr(),
                  style: R.style.boldNormalStyle
                      .copyWith(color: R.color.accentColor),
                ),
              )
            else if (status == BookingDeviceStatus.unavailable)
              TextButton(
                onPressed: () =>
                    context.read<BookingDeviceCheckCubit>().check(),
                child: Text(
                  R.string.retry.tr(),
                  style: R.style.boldNormalStyle
                      .copyWith(color: R.color.accentColor),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
