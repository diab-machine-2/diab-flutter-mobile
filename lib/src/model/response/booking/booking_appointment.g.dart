// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'booking_appointment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BookingAppointmentClinic _$BookingAppointmentClinicFromJson(
        Map<String, dynamic> json) =>
    BookingAppointmentClinic(
      id: json['id'] as String,
      name: json['name'] as String?,
      logoUrl: json['logoUrl'] as String?,
    );

BookingAppointmentBranch _$BookingAppointmentBranchFromJson(
        Map<String, dynamic> json) =>
    BookingAppointmentBranch(
      id: json['id'] as String,
      name: json['name'] as String?,
      address: json['address'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );

BookingAppointmentDoctor _$BookingAppointmentDoctorFromJson(
        Map<String, dynamic> json) =>
    BookingAppointmentDoctor(
      id: json['id'] as String,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      specialtiesText: json['specialtiesText'] as String?,
    );

BookingPatient _$BookingPatientFromJson(Map<String, dynamic> json) =>
    BookingPatient(
      fullName: json['fullName'] as String?,
      phone: json['phone'] as String?,
    );

BookingAttachment _$BookingAttachmentFromJson(Map<String, dynamic> json) =>
    BookingAttachment(
      id: json['id'] as String?,
      url: json['url'] as String?,
      thumbUrl: json['thumbUrl'] as String?,
    );

BookingVideo _$BookingVideoFromJson(Map<String, dynamic> json) => BookingVideo(
      status: json['status'] as String?,
      canJoin: json['canJoin'] as bool? ?? false,
      joinUrl: json['joinUrl'] as String?,
      meetingId: json['meetingId'] as String?,
      password: json['password'] as String?,
    );

BookingAppointment _$BookingAppointmentFromJson(Map<String, dynamic> json) =>
    BookingAppointment(
      id: json['id'] as String,
      code: json['code'] as String?,
      status: $enumDecodeNullable(
              _$BookingAppointmentStatusEnumMap, json['status'],
              unknownValue: BookingAppointmentStatus.unknown) ??
          BookingAppointmentStatus.unknown,
      statusLabel: json['statusLabel'] as String?,
      mode: $enumDecodeNullable(_$BookingModeEnumMap, json['mode'],
          unknownValue: JsonKey.nullForUndefinedEnumValue),
      startAt: json['startAt'] as String?,
      endAt: json['endAt'] as String?,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
      clinic: json['clinic'] == null
          ? null
          : BookingAppointmentClinic.fromJson(
              json['clinic'] as Map<String, dynamic>),
      branch: json['branch'] == null
          ? null
          : BookingAppointmentBranch.fromJson(
              json['branch'] as Map<String, dynamic>),
      doctor: json['doctor'] == null
          ? null
          : BookingAppointmentDoctor.fromJson(
              json['doctor'] as Map<String, dynamic>),
      patient: json['patient'] == null
          ? null
          : BookingPatient.fromJson(json['patient'] as Map<String, dynamic>),
      note: json['note'] as String?,
      attachments: (json['attachments'] as List<dynamic>?)
              ?.map(
                  (e) => BookingAttachment.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      price: (json['price'] as num?)?.toInt() ?? 0,
      paidAmount: (json['paidAmount'] as num?)?.toInt() ?? 0,
      benefit: json['benefit'] == null
          ? null
          : BookingBenefit.fromJson(json['benefit'] as Map<String, dynamic>),
      holdExpiresAt: json['holdExpiresAt'] as String?,
      canCancel: json['canCancel'] as bool? ?? false,
      canReschedule: json['canReschedule'] as bool? ?? false,
      actionDeadline: json['actionDeadline'] as String?,
      actionLocked: json['actionLocked'] as bool? ?? false,
      cancelCode: json['cancelCode'] as String?,
      cancelReasonCode: json['cancelReasonCode'] as String?,
      cancelReason: json['cancelReason'] as String?,
      video: json['video'] == null
          ? null
          : BookingVideo.fromJson(json['video'] as Map<String, dynamic>),
      serverTime: json['serverTime'] as String?,
    );

const _$BookingAppointmentStatusEnumMap = {
  BookingAppointmentStatus.waitingPayment: 'WAITING_PAYMENT',
  BookingAppointmentStatus.waitingConfirm: 'WAITING_CONFIRM',
  BookingAppointmentStatus.waitingDoctor: 'WAITING_DOCTOR',
  BookingAppointmentStatus.confirmed: 'CONFIRMED',
  BookingAppointmentStatus.inProgress: 'IN_PROGRESS',
  BookingAppointmentStatus.completed: 'COMPLETED',
  BookingAppointmentStatus.noShow: 'NO_SHOW',
  BookingAppointmentStatus.cancelled: 'CANCELLED',
  BookingAppointmentStatus.refundPending: 'REFUND_PENDING',
  BookingAppointmentStatus.refunded: 'REFUNDED',
  BookingAppointmentStatus.unknown: 'unknown',
};

const _$BookingModeEnumMap = {
  BookingMode.online: 'online',
  BookingMode.offline: 'offline',
};

BookingAppointmentPage _$BookingAppointmentPageFromJson(
        Map<String, dynamic> json) =>
    BookingAppointmentPage(
      items: (json['items'] as List<dynamic>?)
              ?.map(
                  (e) => BookingAppointment.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      nextCursor: json['nextCursor'] as String?,
      serverTime: json['serverTime'] as String?,
    );
