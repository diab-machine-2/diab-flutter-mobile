import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:permission_handler/permission_handler.dart';

import '../common/booking_dialog.dart';
import '../common/booking_sheet_row.dart';

enum BookingPhotoSource { camera, library }

/// Gets photos from the device: paths of at most [limit] files, empty when
/// the user cancelled. Throws image_picker's [PlatformException].
typedef BookingPhotoPicker = Future<List<String>> Function(
    BookingPhotoSource source, int limit);

/// The system asks for the camera only here, after "Chụp ảnh" (4d); the
/// photo library picker needs no permission of its own on Android 13+ and
/// iOS 14+.
Future<List<String>> pickBookingPhotos(
    BookingPhotoSource source, int limit) async {
  final picker = ImagePicker();
  if (source == BookingPhotoSource.camera || limit == 1) {
    final file = await picker.pickImage(
      source: source == BookingPhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    return [if (file != null) file.path];
  }
  final files = await picker.pickMultiImage(limit: limit);
  // Older systems ignore the limit.
  return [for (final f in files.take(limit)) f.path];
}

/// 4c "Thêm ảnh", then the picker. Empty when nothing was picked; a refused
/// permission explains how to allow it.
Future<List<String>> chooseBookingPhotos(
  BuildContext context, {
  required int limit,
  BookingPhotoPicker picker = pickBookingPhotos,
}) async {
  final source = await showModalBottomSheet<BookingPhotoSource>(
    context: context,
    // The flow runs in a nested Navigator: cover its header too.
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: R.color.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _PhotoSourceSheet(),
  );
  if (source == null) return const [];
  try {
    return await picker(source, limit);
  } on PlatformException catch (e) {
    if (!context.mounted) return const [];
    // camera_access_denied(_without_prompt), photo_access_denied, ..._restricted
    if (e.code.contains('access')) {
      await _explainPermission(context, source);
    } else {
      Message.showToastMessage(
          context, R.string.booking_photo_pick_failed.tr());
    }
    return const [];
  }
}

Future<void> _explainPermission(
    BuildContext context, BookingPhotoSource source) async {
  final camera = source == BookingPhotoSource.camera;
  final open = await showBookingConfirmDialog(
    context,
    title: camera
        ? R.string.booking_camera_denied_title.tr()
        : R.string.gallery_permission_denied_title.tr(),
    message: camera
        ? R.string.booking_camera_denied_message.tr()
        : R.string.booking_library_denied_message.tr(),
    cancelLabel: R.string.close.tr(),
    confirmLabel: R.string.open_settings.tr(),
  );
  if (open) await openAppSettings();
}

class _PhotoSourceSheet extends StatelessWidget {
  const _PhotoSourceSheet();

  @override
  Widget build(BuildContext context) {
    void pick(BookingPhotoSource source) => Navigator.of(context).pop(source);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: R.color.color0xffDADEDF,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              R.string.add_photo.tr(),
              style:
                  R.style.boldXLargeStyle.copyWith(color: R.color.accentColor),
            ),
            const SizedBox(height: 12),
            BookingSheetRow(
              icon: const Icon(Icons.photo_camera),
              label: R.string.benefit_capture_btn_camera.tr(),
              onTap: () => pick(BookingPhotoSource.camera),
            ),
            const SizedBox(height: 12),
            BookingSheetRow(
              icon: const Icon(Icons.image),
              label: R.string.benefit_capture_btn_gallery.tr(),
              onTap: () => pick(BookingPhotoSource.library),
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  R.string.cancel.tr(),
                  style: R.style.boldNormalStyle
                      .copyWith(color: R.color.accentColor, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
