import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

enum BookingPhotoStatus {
  uploading,
  done,

  /// Can be sent again (4e, the retry icon).
  failed,

  /// Over `config.maxImageSizeMb`: only another photo helps.
  tooLarge,
}

/// One photo of HF4, from the moment it is picked. The booking sends the
/// [url] of those that are [BookingPhotoStatus.done].
class BookingPhoto extends Equatable {
  const BookingPhoto({
    required this.id,
    required this.path,
    this.status = BookingPhotoStatus.uploading,
    this.progress = 0,
    this.url,
  });

  final int id;

  /// The picked file, for the thumbnails and the viewer.
  final String path;
  final BookingPhotoStatus status;

  /// 0 to 1 while uploading.
  final double progress;
  final String? url;

  bool get isUploading => status == BookingPhotoStatus.uploading;
  bool get isDone => status == BookingPhotoStatus.done;
  bool get hasFailed =>
      status == BookingPhotoStatus.failed ||
      status == BookingPhotoStatus.tooLarge;

  BookingPhoto copyWith({
    BookingPhotoStatus? status,
    double? progress,
    String? url,
  }) =>
      BookingPhoto(
        id: id,
        path: path,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        url: url ?? this.url,
      );

  @override
  List<Object?> get props => [id, path, status, progress, url];
}

/// Turns a picked photo into the JPEG file to upload; returns its path.
typedef BookingPhotoEncoder = Future<String> Function(String path);

/// Re-encodes to JPEG (iPhones give HEIC) and scales a camera photo down,
/// still large enough to read a lab result. The picked file is kept as it
/// is, and sent unchanged when it can't be re-encoded.
Future<String> encodeBookingPhoto(String path) async {
  try {
    final target = '${Directory.systemTemp.path}/booking_'
        '${DateTime.now().microsecondsSinceEpoch}.jpg';
    final file = await FlutterImageCompress.compressAndGetFile(
      path,
      target,
      minWidth: 1600,
      minHeight: 1600,
      quality: 85,
    );
    return file?.path ?? path;
  } catch (_) {
    return path;
  }
}
