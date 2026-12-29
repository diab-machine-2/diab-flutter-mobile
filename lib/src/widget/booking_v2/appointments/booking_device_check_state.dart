part of 'booking_device_check_cubit.dart';

enum BookingDeviceStatus {
  ready,

  /// No permission: only the phone's settings can change that.
  denied,

  /// Allowed, but it does not open (none, or another app holds it).
  unavailable,
}

sealed class BookingDeviceCheckState {
  const BookingDeviceCheckState();
}

final class BookingDeviceChecking extends BookingDeviceCheckState {
  const BookingDeviceChecking();
}

final class BookingDeviceChecked extends BookingDeviceCheckState {
  const BookingDeviceChecked({
    required this.camera,
    required this.microphone,
    this.preview,
  });

  final BookingDeviceStatus camera;
  final BookingDeviceStatus microphone;

  /// What the front camera sees; set when [camera] is ready.
  final BookingCameraPreview? preview;
}
