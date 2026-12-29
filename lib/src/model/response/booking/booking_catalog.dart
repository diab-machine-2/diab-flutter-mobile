import 'package:json_annotation/json_annotation.dart';

part 'booking_catalog.g.dart';

/// Catalog DTOs of the new DiaB booking flow (`App/BookingApp/...`, BE doc
/// "API đặt khám cho app"). Every field the app can live without is nullable
/// or defaulted, so a backend that hasn't shipped a field yet still parses:
/// the UI hides what is missing instead of failing.
///
/// Date-times stay the server's `+07:00` strings; read them through
/// `BookingTime` (wall clock for display, instant for comparisons) and send
/// a slot's `startAt` back unchanged when booking.

/// Online (telemedicine) or offline (at a clinic branch).
enum BookingMode {
  @JsonValue('online')
  online,
  @JsonValue('offline')
  offline;

  String get apiValue => this == BookingMode.online ? 'online' : 'offline';
}

@JsonSerializable(createToJson: false)
class BookingNamedRef {
  BookingNamedRef({required this.id, this.name});

  final String id;
  final String? name;

  factory BookingNamedRef.fromJson(Map<String, dynamic> json) =>
      _$BookingNamedRefFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingSpecialty {
  BookingSpecialty({
    required this.id,
    this.name,
    this.description,
    this.iconUrl,
    this.kind,
    this.symptomSuggestions = const [],
    this.clinicCount = 0,
    this.doctorCount = 0,
  });

  final String id;
  final String? name;
  final String? description;
  final String? iconUrl;

  /// `normal` | `general` (khám tổng quát) | `unsure` ("Chưa biết chọn gì").
  final String? kind;

  /// Chips on HF4 (reason for the visit).
  final List<String> symptomSuggestions;

  final int clinicCount;
  final int doctorCount;

  bool get isUnsure => kind == 'unsure';

  factory BookingSpecialty.fromJson(Map<String, dynamic> json) =>
      _$BookingSpecialtyFromJson(json);
}

/// One reason of the cancel sheet (`config.cancelReasons`).
@JsonSerializable(createToJson: false)
class BookingCancelReason {
  BookingCancelReason({required this.code, this.label});

  /// `change_plan` | `wrong_booking` | `feeling_better` | `other_place` |
  /// `other`.
  final String code;
  final String? label;

  factory BookingCancelReason.fromJson(Map<String, dynamic> json) =>
      _$BookingCancelReasonFromJson(json);
}

/// Server-side booking rules; the app only displays them.
@JsonSerializable(createToJson: false)
class BookingConfig {
  BookingConfig({
    this.maxNoteLength = 250,
    this.maxImages = 5,
    this.maxImageSizeMb = 10,
    this.reasonRequired = false,
    this.holdMinutes = 10,
    this.cancelBeforeHours = 2,
    this.refundPolicyText,
    this.supportHotline,
    this.zaloOaUrl,
    this.cancelReasons = const [],
  });

  final int maxNoteLength;
  final int maxImages;
  final int maxImageSizeMb;
  final bool reasonRequired;
  final int holdMinutes;
  final int cancelBeforeHours;
  final String? refundPolicyText;
  final String? supportHotline;
  final String? zaloOaUrl;

  /// The fixed reasons of the cancel sheet, in order; the app writes none.
  final List<BookingCancelReason> cancelReasons;

  factory BookingConfig.fromJson(Map<String, dynamic> json) =>
      _$BookingConfigFromJson(json);
}

/// `GET bootstrap`: loaded in the background at app start and kept on disk,
/// so HF1 renders without waiting. [version] changes when the catalog does.
@JsonSerializable(createToJson: false)
class BookingBootstrap {
  BookingBootstrap({
    this.specialties = const [],
    BookingConfig? config,
    this.version,
    this.serverTime,
  }) : config = config ?? BookingConfig();

  final List<BookingSpecialty> specialties;
  final BookingConfig config;
  final String? version;
  final String? serverTime;

  factory BookingBootstrap.fromJson(Map<String, dynamic> json) =>
      _$BookingBootstrapFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingBranch {
  BookingBranch({
    required this.id,
    this.name,
    this.address,
    this.latitude,
    this.longitude,
    this.phone,
    this.openingHours,
    this.status,
    this.nextAvailableAt,
  });

  final String id;
  final String? name;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? phone;
  final String? openingHours;

  /// `open` | `temporarily_closed`.
  final String? status;

  /// null = no free slot in the next 30 days ("Hết lịch").
  final String? nextAvailableAt;

  bool get isTemporarilyClosed => status == 'temporarily_closed';
  bool get hasLocation => latitude != null && longitude != null;

  factory BookingBranch.fromJson(Map<String, dynamic> json) =>
      _$BookingBranchFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingClinic {
  BookingClinic({
    required this.id,
    this.name,
    this.description,
    this.logoUrl,
    this.supportsOnline = false,
    this.supportsOffline = false,
    this.allowChooseDoctor = true,
    this.basePrice,
    this.defaultDurationMinutes,
    this.specialties = const [],
    this.ratingAverage,
    this.ratingCount = 0,
    this.branches = const [],
    this.nextOnlineAvailableAt,
  });

  final String id;
  final String? name;
  final String? description;
  final String? logoUrl;
  final bool supportsOnline;
  final bool supportsOffline;

  /// false = skip HF2c (choose doctor).
  final bool allowChooseDoctor;

  /// Price and duration for "Để DiaB chọn".
  final int? basePrice;
  final int? defaultDurationMinutes;
  final List<BookingNamedRef> specialties;

  /// null until reviews have data: hide the stars.
  final double? ratingAverage;
  final int ratingCount;

  /// Empty for `mode=online`.
  final List<BookingBranch> branches;
  final String? nextOnlineAvailableAt;

  BookingBranch? branchById(String? id) {
    for (final b in branches) {
      if (b.id == id) return b;
    }
    return null;
  }

  factory BookingClinic.fromJson(Map<String, dynamic> json) =>
      _$BookingClinicFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingEducation {
  BookingEducation({this.major, this.school});

  final String? major;
  final String? school;

  factory BookingEducation.fromJson(Map<String, dynamic> json) =>
      _$BookingEducationFromJson(json);
}

/// One patient review on BS2b.
@JsonSerializable(createToJson: false)
class BookingReview {
  BookingReview({this.score, this.label, this.comment});

  /// Out of 5.
  final double? score;

  /// "Xuất sắc".
  final String? label;
  final String? comment;

  factory BookingReview.fromJson(Map<String, dynamic> json) =>
      _$BookingReviewFromJson(json);
}

/// A half-day with free slots, for the expandable row on HF2c.
@JsonSerializable(createToJson: false)
class BookingDoctorSession {
  BookingDoctorSession({this.date, this.period, this.availableCount = 0});

  /// `yyyy-MM-dd`.
  final String? date;

  /// `morning` | `afternoon` | `evening`.
  final String? period;
  final int availableCount;

  factory BookingDoctorSession.fromJson(Map<String, dynamic> json) =>
      _$BookingDoctorSessionFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingDoctor {
  BookingDoctor({
    required this.id,
    this.fullName,
    this.title,
    this.displayName,
    this.avatarUrl,
    this.bio,
    this.yearsExperience,
    this.languages = const [],
    this.education = const [],
    this.onlinePrice,
    this.offlinePrice,
    this.durationMinutes,
    this.specialties = const [],
    this.clinics = const [],
    this.nextAvailableAt,
    this.nextSessions = const [],
    this.visitedBefore = false,
    this.ratingAverage,
    this.ratingCount = 0,
    this.ratingLabel,
    this.reviews = const [],
  });

  final String id;
  final String? fullName;
  final String? title;
  final String? displayName;
  final String? avatarUrl;
  final String? bio;
  final int? yearsExperience;
  final List<String> languages;
  final List<BookingEducation> education;
  final int? onlinePrice;
  final int? offlinePrice;
  final int? durationMinutes;
  final List<BookingNamedRef> specialties;
  final List<BookingNamedRef> clinics;

  /// "Sớm nhất" on HF2c; null = nothing free in 30 days.
  final String? nextAvailableAt;
  final List<BookingDoctorSession> nextSessions;

  /// "Đã khám" badge.
  final bool visitedBefore;
  final double? ratingAverage;
  final int ratingCount;
  final String? ratingLabel;

  /// The latest few; empty until patients can review: hide the part.
  final List<BookingReview> reviews;

  String get nameForDisplay => displayName ?? fullName ?? '';

  int? priceFor(BookingMode mode) =>
      mode == BookingMode.online ? onlinePrice : offlinePrice;

  factory BookingDoctor.fromJson(Map<String, dynamic> json) =>
      _$BookingDoctorFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingSlot {
  BookingSlot({
    required this.startAt,
    this.endAt,
    this.available = false,
    this.unavailableReason,
    this.branchId,
    this.availableDoctorCount = 0,
  });

  /// Send back unchanged as `startAt` when booking.
  final String startAt;
  final String? endAt;
  final bool available;

  /// `past` | `full` | `zoom_full` (online: every Zoom room taken).
  final String? unavailableReason;
  final String? branchId;
  final int availableDoctorCount;

  factory BookingSlot.fromJson(Map<String, dynamic> json) =>
      _$BookingSlotFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingSlotDay {
  BookingSlotDay({
    required this.date,
    this.hasAvailable = false,
    this.slots = const [],
  });

  /// `yyyy-MM-dd`.
  final String date;

  /// false = grey out the whole day on the date strip.
  final bool hasAvailable;
  final List<BookingSlot> slots;

  factory BookingSlotDay.fromJson(Map<String, dynamic> json) =>
      _$BookingSlotDayFromJson(json);
}

/// `GET slots`: up to 30 days in one request.
@JsonSerializable(createToJson: false)
class BookingSlotResult {
  BookingSlotResult({
    this.clinicId,
    this.mode,
    this.doctorId,
    this.price,
    this.durationMinutes,
    this.days = const [],
  });

  final String? clinicId;
  @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
  final BookingMode? mode;
  final String? doctorId;

  /// Price shown on HF5.
  final int? price;
  final int? durationMinutes;
  final List<BookingSlotDay> days;

  factory BookingSlotResult.fromJson(Map<String, dynamic> json) =>
      _$BookingSlotResultFromJson(json);
}

/// Steps the server's flow configuration can show, in `AppFlow.steps` order.
enum BookingStep {
  need,
  location,
  clinic,
  branch,
  doctor,
  time,
  reason,
  review,
  payment;

  /// Whether the step is its own screen. Per the Figma offline happy flow:
  /// `location` (HF1b) is the OS permission prompt over HF2, and `branch`
  /// (HF2b) is the clinic card expanded in place on HF2 ("Chọn chi nhánh").
  bool get isScreen =>
      this != BookingStep.location && this != BookingStep.branch;

  static BookingStep? fromApi(String? value) {
    for (final s in BookingStep.values) {
      if (s.name == value) return s;
    }
    return null;
  }
}

/// `GET flow`: which steps show for the current choice. The server rejects
/// a booking that skips a required step (`booking_invalid`).
@JsonSerializable(createToJson: false)
class BookingFlow {
  BookingFlow({
    this.askLocation = false,
    this.chooseClinic = true,
    this.chooseBranch = true,
    this.doctorChoice,
    this.reason,
    this.payment = false,
    this.steps = const [],
    this.clinicId,
    this.branchId,
  });

  final bool askLocation;
  final bool chooseClinic;
  final bool chooseBranch;

  /// `customer` (offers "Để DiaB chọn") | `required` | `off` (skip doctor).
  final String? doctorChoice;

  /// `required` | `optional` | `off`.
  final String? reason;
  final bool payment;

  /// Raw step names; unknown names are dropped by [orderedSteps].
  final List<String> steps;

  /// The clinic the server picked when `steps` has no "clinic" (the need
  /// has one clinic, or the app passed `clinicId`); null otherwise.
  final String? clinicId;

  /// The branch the server picked when `steps` has no "branch" (offline,
  /// one open branch); null otherwise.
  final String? branchId;

  /// The server skips the clinic pick: the app must settle one itself.
  bool get skipsClinic =>
      orderedSteps.isNotEmpty && !orderedSteps.contains(BookingStep.clinic);

  List<BookingStep> get orderedSteps =>
      steps.map(BookingStep.fromApi).whereType<BookingStep>().toList();

  bool get canLetDiabChoose => doctorChoice == 'customer';
  bool get skipsDoctor => doctorChoice == 'off';
  bool get reasonRequired => reason == 'required';
  bool get skipsReason => reason == 'off';

  factory BookingFlow.fromJson(Map<String, dynamic> json) =>
      _$BookingFlowFromJson(json);
}
