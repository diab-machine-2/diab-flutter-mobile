import 'package:dotted_border/dotted_border.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';

import '../common/booking_photo_viewer.dart';
import '../flow/booking_photo.dart';

/// "Hình ảnh · 3/5" with the photos and the "Thêm ảnh" tile (HF4, 4e).
class BookingPhotoStrip extends StatelessWidget {
  const BookingPhotoStrip({
    super.key,
    required this.photos,
    required this.maxPhotos,
    required this.maxSizeMb,
    required this.canAdd,
    required this.onAdd,
    required this.onOpen,
    required this.onRetry,
    required this.onRemove,
  });

  final List<BookingPhoto> photos;
  final int maxPhotos;
  final int maxSizeMb;
  final bool canAdd;
  final VoidCallback onAdd;
  final ValueChanged<BookingPhoto> onOpen;
  final ValueChanged<BookingPhoto> onRetry;
  final ValueChanged<BookingPhoto> onRemove;

  @override
  Widget build(BuildContext context) {
    final kept = photos.where((p) => !p.hasFailed).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          R.string.booking_photo_count.tr(args: ['$kept', '$maxPhotos']),
          style: R.style.normalTextStyle.neutral3,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, photo) in photos.indexed)
              _PhotoTile(
                key: ValueKey(photo.id),
                photo: photo,
                number: i + 1,
                onTap: photo.status == BookingPhotoStatus.failed
                    ? () => onRetry(photo)
                    : () => onOpen(photo),
                onRemove: () => onRemove(photo),
              ),
            if (canAdd) _AddTile(onTap: onAdd),
          ],
        ),
        for (final (i, photo) in photos.indexed)
          if (photo.hasFailed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  photo.status == BookingPhotoStatus.tooLarge
                      ? R.string.booking_photo_too_large
                          .tr(args: ['${i + 1}', '$maxSizeMb'])
                      : R.string.booking_photo_failed.tr(args: ['${i + 1}']),
                  style: R.style.smallTextStyle
                      .copyWith(color: R.color.attentionText),
                ),
              ),
            ),
      ],
    );
  }
}

const double _tile = 72;

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    super.key,
    required this.photo,
    required this.number,
    required this.onTap,
    required this.onRemove,
  });

  final BookingPhoto photo;
  final int number;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final failed = photo.hasFailed;
    final canRetry = photo.status == BookingPhotoStatus.failed;
    final percent = (photo.progress * 100).round();
    return SizedBox.square(
      dimension: _tile,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: (canRetry
                    ? R.string.booking_photo_retry
                    : R.string.booking_photo_view)
                .tr(args: ['$number']),
            value: photo.isUploading ? '$percent%' : null,
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                foregroundDecoration: failed
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: R.color.attentionText, width: 2),
                      )
                    : null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      BookingPhotoImage(photo: photo, cacheWidth: 216),
                      if (photo.isUploading) _uploading(percent),
                      if (failed)
                        ColoredBox(
                          color:
                              R.color.attentionText.withValues(alpha: 0.55),
                          child: Icon(
                            canRetry
                                ? Icons.refresh_rounded
                                : Icons.error_outline_rounded,
                            color: R.color.white,
                            size: 28,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Drawn 20 wide as in Figma, 36 to the touch.
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: R.string.booking_photo_delete.tr(args: ['$number']),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: R.color.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.close, size: 13, color: R.color.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _uploading(int percent) => ColoredBox(
        color: R.color.black.withValues(alpha: 0.45),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(
                // Encoding first: no bytes sent yet.
                value: photo.progress == 0 ? null : photo.progress,
                strokeWidth: 3,
                color: R.color.white,
                backgroundColor: R.color.white.withValues(alpha: 0.35),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$percent%',
              textScaler: TextScaler.noScaling,
              style: R.style.boldSmallStyle
                  .copyWith(color: R.color.white, fontSize: 11, height: 1.1),
            ),
          ],
        ),
      );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: DottedBorder(
        color: R.color.mainColor,
        strokeWidth: 1,
        dashPattern: const [4, 3],
        borderType: BorderType.RRect,
        radius: const Radius.circular(12),
        padding: EdgeInsets.zero,
        child: Material(
          color: R.color.backgroundColorNew,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox.square(
              dimension: _tile,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.image, size: 24, color: R.color.accentColor),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        R.string.add_photo.tr(),
                        style: R.style.boldSmallStyle.copyWith(
                            color: R.color.accentColor, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
