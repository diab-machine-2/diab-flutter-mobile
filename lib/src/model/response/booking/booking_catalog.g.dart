// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'booking_catalog.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BookingNamedRef _$BookingNamedRefFromJson(Map<String, dynamic> json) =>
    BookingNamedRef(
      id: json['id'] as String,
      name: json['name'] as String?,
    );

BookingSpecialty _$BookingSpecialtyFromJson(Map<String, dynamic> json) =>
    BookingSpecialty(
      id: json['id'] as String,
      name: json['name'] as String?,
      description: json['description'] as String?,
      iconUrl: json['iconUrl'] as String?,
      kind: json['kind'] as String?,
      symptomSuggestions: (json['symptomSuggestions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      clinicCount: (json['clinicCount'] as num?)?.toInt() ?? 0,
      doctorCount: (json['doctorCount'] as num?)?.toInt() ?? 0,
    );

BookingCancelReason _$BookingCancelReasonFromJson(Map<String, dynamic> json) =>
    BookingCancelReason(
      code: json['code'] as String,
      label: json['label'] as String?,
    );

BookingConfig _$BookingConfigFromJson(Map<String, dynamic> json) =>
    BookingConfig(
      maxNoteLength: (json['maxNoteLength'] as num?)?.toInt() ?? 250,
      maxImages: (json['maxImages'] as num?)?.toInt() ?? 5,
      maxImageSizeMb: (json['maxImageSizeMb'] as num?)?.toInt() ?? 10,
      reasonRequired: json['reasonRequired'] as bool? ?? false,
      holdMinutes: (json['holdMinutes'] as num?)?.toInt() ?? 10,
      cancelBeforeHours: (json['cancelBeforeHours'] as num?)?.toInt() ?? 2,
      refundPolicyText: json['refundPolicyText'] as String?,
      supportHotline: json['supportHotline'] as String?,
      zaloOaUrl: json['zaloOaUrl'] as String?,
      cancelReasons: (json['cancelReasons'] as List<dynamic>?)
              ?.map((e) =>
                  BookingCancelReason.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

BookingBootstrap _$BookingBootstrapFromJson(Map<String, dynamic> json) =>
    BookingBootstrap(
      specialties: (json['specialties'] as List<dynamic>?)
              ?.map((e) => BookingSpecialty.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      config: json['config'] == null
          ? null
          : BookingConfig.fromJson(json['config'] as Map<String, dynamic>),
      version: json['version'] as String?,
      serverTime: json['serverTime'] as String?,
    );

BookingBranch _$BookingBranchFromJson(Map<String, dynamic> json) =>
    BookingBranch(
      id: json['id'] as String,
      name: json['name'] as String?,
      address: json['address'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      phone: json['phone'] as String?,
      openingHours: json['openingHours'] as String?,
      status: json['status'] as String?,
      nextAvailableAt: json['nextAvailableAt'] as String?,
    );

BookingClinic _$BookingClinicFromJson(Map<String, dynamic> json) =>
    BookingClinic(
      id: json['id'] as String,
      name: json['name'] as String?,
      description: json['description'] as String?,
      logoUrl: json['logoUrl'] as String?,
      supportsOnline: json['supportsOnline'] as bool? ?? false,
      supportsOffline: json['supportsOffline'] as bool? ?? false,
      allowChooseDoctor: json['allowChooseDoctor'] as bool? ?? true,
      basePrice: (json['basePrice'] as num?)?.toInt(),
      defaultDurationMinutes: (json['defaultDurationMinutes'] as num?)?.toInt(),
      specialties: (json['specialties'] as List<dynamic>?)
              ?.map((e) => BookingNamedRef.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      ratingAverage: (json['ratingAverage'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
      branches: (json['branches'] as List<dynamic>?)
              ?.map((e) => BookingBranch.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      nextOnlineAvailableAt: json['nextOnlineAvailableAt'] as String?,
    );

BookingEducation _$BookingEducationFromJson(Map<String, dynamic> json) =>
    BookingEducation(
      major: json['major'] as String?,
      school: json['school'] as String?,
    );

BookingReview _$BookingReviewFromJson(Map<String, dynamic> json) =>
    BookingReview(
      score: (json['score'] as num?)?.toDouble(),
      label: json['label'] as String?,
      comment: json['comment'] as String?,
    );

BookingDoctorSession _$BookingDoctorSessionFromJson(
        Map<String, dynamic> json) =>
    BookingDoctorSession(
      date: json['date'] as String?,
      period: json['period'] as String?,
      availableCount: (json['availableCount'] as num?)?.toInt() ?? 0,
    );

BookingDoctor _$BookingDoctorFromJson(Map<String, dynamic> json) =>
    BookingDoctor(
      id: json['id'] as String,
      fullName: json['fullName'] as String?,
      title: json['title'] as String?,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      bio: json['bio'] as String?,
      yearsExperience: (json['yearsExperience'] as num?)?.toInt(),
      languages: (json['languages'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      education: (json['education'] as List<dynamic>?)
              ?.map((e) => BookingEducation.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      onlinePrice: (json['onlinePrice'] as num?)?.toInt(),
      offlinePrice: (json['offlinePrice'] as num?)?.toInt(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      specialties: (json['specialties'] as List<dynamic>?)
              ?.map((e) => BookingNamedRef.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      clinics: (json['clinics'] as List<dynamic>?)
              ?.map((e) => BookingNamedRef.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      nextAvailableAt: json['nextAvailableAt'] as String?,
      nextSessions: (json['nextSessions'] as List<dynamic>?)
              ?.map((e) =>
                  BookingDoctorSession.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      visitedBefore: json['visitedBefore'] as bool? ?? false,
      ratingAverage: (json['ratingAverage'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
      ratingLabel: json['ratingLabel'] as String?,
      reviews: (json['reviews'] as List<dynamic>?)
              ?.map((e) => BookingReview.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

BookingSlot _$BookingSlotFromJson(Map<String, dynamic> json) => BookingSlot(
      startAt: json['startAt'] as String,
      endAt: json['endAt'] as String?,
      available: json['available'] as bool? ?? false,
      unavailableReason: json['unavailableReason'] as String?,
      branchId: json['branchId'] as String?,
      availableDoctorCount:
          (json['availableDoctorCount'] as num?)?.toInt() ?? 0,
    );

BookingSlotDay _$BookingSlotDayFromJson(Map<String, dynamic> json) =>
    BookingSlotDay(
      date: json['date'] as String,
      hasAvailable: json['hasAvailable'] as bool? ?? false,
      slots: (json['slots'] as List<dynamic>?)
              ?.map((e) => BookingSlot.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

BookingSlotResult _$BookingSlotResultFromJson(Map<String, dynamic> json) =>
    BookingSlotResult(
      clinicId: json['clinicId'] as String?,
      mode: $enumDecodeNullable(_$BookingModeEnumMap, json['mode'],
          unknownValue: JsonKey.nullForUndefinedEnumValue),
      doctorId: json['doctorId'] as String?,
      price: (json['price'] as num?)?.toInt(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      days: (json['days'] as List<dynamic>?)
              ?.map((e) => BookingSlotDay.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

const _$BookingModeEnumMap = {
  BookingMode.online: 'online',
  BookingMode.offline: 'offline',
};

BookingFlow _$BookingFlowFromJson(Map<String, dynamic> json) => BookingFlow(
      askLocation: json['askLocation'] as bool? ?? false,
      chooseClinic: json['chooseClinic'] as bool? ?? true,
      chooseBranch: json['chooseBranch'] as bool? ?? true,
      doctorChoice: json['doctorChoice'] as String?,
      reason: json['reason'] as String?,
      payment: json['payment'] as bool? ?? false,
      steps:
          (json['steps'] as List<dynamic>?)?.map((e) => e as String).toList() ??
              const [],
      clinicId: json['clinicId'] as String?,
      branchId: json['branchId'] as String?,
    );
