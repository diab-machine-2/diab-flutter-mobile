// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'booking_requests.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Map<String, dynamic> _$CreateBookingAppointmentRequestToJson(
    CreateBookingAppointmentRequest instance) {
  final val = <String, dynamic>{
    'clinicId': instance.clinicId,
    'mode': instance.mode,
    'startAt': instance.startAt,
  };

  void writeNotNull(String key, dynamic value) {
    if (value != null) {
      val[key] = value;
    }
  }

  writeNotNull('branchId', instance.branchId);
  writeNotNull('doctorId', instance.doctorId);
  writeNotNull('specialtyId', instance.specialtyId);
  writeNotNull('note', instance.note);
  writeNotNull('photoUrls', instance.photoUrls);
  writeNotNull('expectedPrice', instance.expectedPrice);
  writeNotNull('useBenefit', instance.useBenefit);
  writeNotNull('fullName', instance.fullName);
  writeNotNull('phone', instance.phone);
  return val;
}

Map<String, dynamic> _$RescheduleBookingRequestToJson(
    RescheduleBookingRequest instance) {
  final val = <String, dynamic>{
    'startAt': instance.startAt,
  };

  void writeNotNull(String key, dynamic value) {
    if (value != null) {
      val[key] = value;
    }
  }

  writeNotNull('branchId', instance.branchId);
  return val;
}

Map<String, dynamic> _$CancelBookingRequestToJson(
    CancelBookingRequest instance) {
  final val = <String, dynamic>{};

  void writeNotNull(String key, dynamic value) {
    if (value != null) {
      val[key] = value;
    }
  }

  writeNotNull('reasonCode', instance.reasonCode);
  writeNotNull('reason', instance.reason);
  return val;
}
