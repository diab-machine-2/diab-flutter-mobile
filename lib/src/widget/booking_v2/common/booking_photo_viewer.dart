import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';

import '../flow/booking_flow_cubit.dart';

/// Picture of a picked photo; an icon when the file can't be shown.
class BookingPhotoImage extends StatelessWidget {
  const BookingPhotoImage({
    super.key,
    required this.photo,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final BookingPhoto photo;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) => Image.file(
        File(photo.path),
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => ColoredBox(
          color: R.color.neutralBg1,
          child: Center(
            child: Icon(Icons.image_outlined, color: R.color.grey, size: 24),
          ),
        ),
      );
}

/// 4f: the photos full screen. Swipe between them, delete the one shown.
/// Closes by itself when the last one is deleted.
Future<void> showBookingPhotoViewer(
  BuildContext context, {
  required int initialId,
}) {
  final flow = context.read<BookingFlowCubit>();
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: flow,
        child: _BookingPhotoViewer(initialId: initialId),
      ),
    ),
  );
}

class _BookingPhotoViewer extends StatelessWidget {
  const _BookingPhotoViewer({required this.initialId});

  final int initialId;

  void _delete(BuildContext context, List<BookingPhoto> photos, int index) {
    context.read<BookingFlowCubit>().removePhoto(photos[index].id);
    if (photos.length == 1) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final photos = context.select((BookingFlowCubit c) => c.state.photos);
    if (photos.isEmpty) return ColoredBox(color: R.color.black);
    return BookingPhotoGallery(
      count: photos.length,
      initialIndex: photos.indexWhere((p) => p.id == initialId),
      photo: (i, thumb) => BookingPhotoImage(
        photo: photos[i],
        fit: thumb ? BoxFit.cover : BoxFit.contain,
        cacheWidth: thumb ? 168 : null,
      ),
      onDelete: (i) => _delete(context, photos, i),
    );
  }
}

/// Photos full screen on black, with their thumbnails below. No bin without
/// [onDelete] (photos already sent).
class BookingPhotoGallery extends StatefulWidget {
  const BookingPhotoGallery({
    super.key,
    required this.count,
    required this.photo,
    this.initialIndex = 0,
    this.onDelete,
  });

  final int count;
  final int initialIndex;
  final Widget Function(int index, bool thumb) photo;
  final ValueChanged<int>? onDelete;

  @override
  State<BookingPhotoGallery> createState() => _BookingPhotoGalleryState();
}

class _BookingPhotoGalleryState extends State<BookingPhotoGallery> {
  late int _index = widget.initialIndex < 0 ? 0 : widget.initialIndex;
  late final _pages = PageController(initialPage: _index);

  @override
  void didUpdateWidget(BookingPhotoGallery old) {
    super.didUpdateWidget(old);
    // The last photo was deleted: the one before it is shown.
    if (_index >= widget.count) _index = widget.count - 1;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final index = _index;
    final onDelete = widget.onDelete;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: R.color.black,
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: R.string.close.tr(),
                    icon: Icon(Icons.close, color: R.color.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      '${index + 1}/$count',
                      textAlign: TextAlign.center,
                      style: R.style.boldLargeStyle
                          .copyWith(color: R.color.white),
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      tooltip: R.string.delete.tr(),
                      icon: Icon(Icons.delete, color: R.color.white),
                      onPressed: () => onDelete(index),
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: count,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => InteractiveViewer(
                    child: widget.photo(i, false),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: count,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Semantics(
                    button: true,
                    selected: i == index,
                    label: R.string.booking_photo_view.tr(args: ['${i + 1}']),
                    child: GestureDetector(
                      onTap: () => _pages.animateToPage(i,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut),
                      child: Container(
                        width: 56,
                        foregroundDecoration: i == index
                            ? BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: R.color.color0xffE5B440, width: 2),
                              )
                            : null,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: widget.photo(i, true),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
