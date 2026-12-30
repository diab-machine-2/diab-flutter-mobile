import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:medical/src/model/app_api.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/service/app_client.dart';

/// Serve the booking flow from canned data instead of the backend:
/// `fvm flutter run --dart-define=BOOKING_MOCK=true`. Never on in release.
const bool kBookingMockEnabled =
    bool.fromEnvironment('BOOKING_MOCK') && !kReleaseMode;

/// Where [BookingRepository] gets its raw `{ meta, data }` envelopes: the
/// backend ([BookingApiSource]) or canned data ([BookingMockSource]).
/// Implementations throw on failure (DioException or BookingFailure); the
/// repository turns that into a BookingResult.
abstract interface class BookingDataSource {
  Future<dynamic> bootstrap();

  Future<dynamic> specialties({String? mode});

  Future<dynamic> clinics({String? specialtyId, String? mode});

  Future<dynamic> clinic(String id);

  Future<dynamic> doctors({
    String? clinicId,
    String? mode,
    String? branchId,
    String? specialtyId,
  });

  Future<dynamic> doctor(String id);

  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  });

  Future<dynamic> flow({String? mode, String? specialtyId, String? clinicId});

  Future<dynamic> benefit({
    required String clinicId,
    required String mode,
    String? specialtyId,
    String? doctorId,
  });

  Future<dynamic> createAppointment(
      String idempotencyKey, CreateBookingAppointmentRequest body);

  Future<dynamic> appointments({String? tab, String? cursor});

  Future<dynamic> appointment(String id);

  Future<dynamic> reschedule(String id, RescheduleBookingRequest body);

  Future<dynamic> cancel(String id, CancelBookingRequest body);

  Future<dynamic> paymentUrl(String id);

  Future<dynamic> paymentState(String id);

  /// Uploads the JPEG at [path]; [onProgress] gets bytes sent and total.
  Future<dynamic> uploadImage(String path,
      {void Function(int sent, int total)? onProgress});
}

/// The backend, through [AppApi] (`App/BookingApp/...`).
class BookingApiSource implements BookingDataSource {
  BookingApiSource({AppApi? api}) : _api = api;

  final AppApi? _api;

  AppApi get _client => _api ?? AppClient().appClient;

  @override
  Future<dynamic> bootstrap() => _client.bookingBootstrap();

  @override
  Future<dynamic> specialties({String? mode}) =>
      _client.bookingSpecialties(mode: mode);

  @override
  Future<dynamic> clinics({String? specialtyId, String? mode}) =>
      _client.bookingClinics(specialtyId: specialtyId, mode: mode);

  @override
  Future<dynamic> clinic(String id) => _client.bookingClinic(id);

  @override
  Future<dynamic> doctors({
    String? clinicId,
    String? mode,
    String? branchId,
    String? specialtyId,
  }) =>
      _client.bookingDoctors(
        clinicId: clinicId,
        mode: mode,
        branchId: branchId,
        specialtyId: specialtyId,
      );

  @override
  Future<dynamic> doctor(String id) => _client.bookingDoctor(id);

  @override
  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  }) =>
      _client.bookingSlots(
        clinicId: clinicId,
        mode: mode,
        branchId: branchId,
        doctorId: doctorId,
        from: from,
        days: days,
        excludeAppointmentId: excludeAppointmentId,
      );

  @override
  Future<dynamic> flow({String? mode, String? specialtyId, String? clinicId}) =>
      _client.bookingFlow(
          mode: mode, specialtyId: specialtyId, clinicId: clinicId);

  @override
  Future<dynamic> benefit({
    required String clinicId,
    required String mode,
    String? specialtyId,
    String? doctorId,
  }) =>
      _client.bookingBenefit(
        clinicId: clinicId,
        mode: mode,
        specialtyId: specialtyId,
        doctorId: doctorId,
      );

  @override
  Future<dynamic> createAppointment(
          String idempotencyKey, CreateBookingAppointmentRequest body) =>
      _client.bookingCreateAppointment(idempotencyKey, body);

  @override
  Future<dynamic> appointments({String? tab, String? cursor}) =>
      _client.bookingAppointments(tab: tab, cursor: cursor);

  @override
  Future<dynamic> appointment(String id) => _client.bookingAppointment(id);

  @override
  Future<dynamic> reschedule(String id, RescheduleBookingRequest body) =>
      _client.bookingReschedule(id, body);

  @override
  Future<dynamic> cancel(String id, CancelBookingRequest body) =>
      _client.bookingCancel(id, body);

  @override
  Future<dynamic> paymentUrl(String id) => _client.bookingPaymentUrl(id);

  @override
  Future<dynamic> paymentState(String id) => _client.bookingPaymentState(id);

  @override
  Future<dynamic> uploadImage(String path,
          {void Function(int sent, int total)? onProgress}) async =>
      _client.bookingUploadImage(
        [
          await MultipartFile.fromFile(path,
              contentType: DioMediaType('image', 'jpeg')),
        ],
        onSendProgress: onProgress,
      );
}
