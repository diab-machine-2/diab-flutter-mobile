import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:permission_handler/permission_handler.dart';

part 'booking_device_check_state.dart';

/// An open camera: its picture, and how to let go of it.
class BookingCameraPreview {
  const BookingCameraPreview({required this.view, required this.dispose});

  final Widget view;
  final Future<void> Function() dispose;
}

/// The phone's camera and microphone. Tests replace it.
class BookingDevices {
  const BookingDevices();

  /// Asks the system when [ask] is set, else only reads what was answered.
  Future<bool> allowed(Permission permission, {required bool ask}) async =>
      (ask ? await permission.request() : await permission.status).isGranted;

  /// Null when the phone has no camera.
  Future<BookingCameraPreview?> openCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return null;
    final controller = CameraController(
      cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first),
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
    final size = controller.value.previewSize;
    return BookingCameraPreview(
      view: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          // The sensor's own size, which is landscape.
          width: size?.height ?? 3,
          height: size?.width ?? 4,
          child: CameraPreview(controller),
        ),
      ),
      dispose: controller.dispose,
    );
  }
}

/// VK3 "Kiểm tra camera & mic".
class BookingDeviceCheckCubit extends Cubit<BookingDeviceCheckState> {
  BookingDeviceCheckCubit([this._devices = const BookingDevices()])
      : super(const BookingDeviceChecking());

  final BookingDevices _devices;
  BookingCameraPreview? _preview;
  bool _checking = false;

  /// [ask]: false when coming back from the phone's settings, so the system's
  /// question does not pop up again.
  Future<void> check({bool ask = true}) async {
    if (_checking) return;
    _checking = true;
    try {
      await _release();
      if (isClosed) return;
      emit(const BookingDeviceChecking());
      // One after the other: the system shows one question at a time.
      final cameraAllowed = await _allowed(Permission.camera, ask);
      final microphoneAllowed = await _allowed(Permission.microphone, ask);
      if (cameraAllowed && !isClosed) {
        try {
          _preview = await _devices.openCamera();
        } catch (_) {
          // Said below: the camera is unavailable.
        }
      }
      if (isClosed) {
        await _release();
        return;
      }
      emit(BookingDeviceChecked(
        camera: !cameraAllowed
            ? BookingDeviceStatus.denied
            : _preview == null
                ? BookingDeviceStatus.unavailable
                : BookingDeviceStatus.ready,
        microphone: microphoneAllowed
            ? BookingDeviceStatus.ready
            : BookingDeviceStatus.denied,
        preview: _preview,
      ));
    } finally {
      _checking = false;
    }
  }

  Future<bool> _allowed(Permission permission, bool ask) async {
    try {
      return await _devices.allowed(permission, ask: ask);
    } catch (_) {
      return false;
    }
  }

  /// The app went to the background: the camera belongs to others now.
  Future<void> pause() async {
    if (_checking || _preview == null) return;
    emit(const BookingDeviceChecking());
    await _release();
  }

  Future<void> _release() async {
    final preview = _preview;
    _preview = null;
    await preview?.dispose();
  }

  @override
  Future<void> close() async {
    await super.close();
    await _release();
  }
}
