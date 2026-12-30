import 'package:json_annotation/json_annotation.dart';

import 'booking_benefit.dart';
import 'booking_catalog.dart';

part 'booking_appointment.g.dart';

/// Appointment status of the new booking flow. [unknown] absorbs any value
/// a newer backend adds, so an old app still lists the appointment.
enum BookingAppointmentStatus {
  @JsonValue('WAITING_PAYMENT')
  waitingPayment,
  @JsonValue('WAITING_CONFIRM')
  waitingConfirm,
  @JsonValue('WAITING_DOCTOR')
  waitingDoctor,
  @JsonValue('CONFIRMED')
  confirmed,
  @JsonValue('IN_PROGRESS')
  inProgress,
  @JsonValue('COMPLETED')
  completed,
  @JsonValue('NO_SHOW')
  noShow,
  @JsonValue('CANCELLED')
  cancelled,
  @JsonValue('REFUND_PENDING')
  refundPending,
  @JsonValue('REFUNDED')
  refunded,
  unknown;

  /// Statuses listed under "Sắp tới" (`tab=upcoming`).
  bool get isUpcoming => const {
        waitingPayment,
        waitingConfirm,
        waitingDoctor,
        confirmed,
        inProgress,
      }.contains(this);

  bool get isCancelled =>
      this == cancelled || this == refundPending || this == refunded;
}

@JsonSerializable(createToJson: false)
class BookingAppointmentClinic {
  BookingAppointmentClinic({required this.id, this.name, this.logoUrl});

  final String id;
  final String? name;
  final String? logoUrl;

  factory BookingAppointmentClinic.fromJson(Map<String, dynamic> json) =>
      _$BookingAppointmentClinicFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingAppointmentBranch {
  BookingAppointmentBranch({
    required this.id,
    this.name,
    this.address,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String? name;
  final String? address;
  final double? latitude;
  final double? longitude;

  factory BookingAppointmentBranch.fromJson(Map<String, dynamic> json) =>
      _$BookingAppointmentBranchFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingAppointmentDoctor {
  BookingAppointmentDoctor({
    required this.id,
    this.displayName,
    this.avatarUrl,
    this.specialtiesText,
  });

  final String id;
  final String? displayName;
  final String? avatarUrl;
  final String? specialtiesText;

  factory BookingAppointmentDoctor.fromJson(Map<String, dynamic> json) =>
      _$BookingAppointmentDoctorFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingPatient {
  BookingPatient({this.fullName, this.phone});

  final String? fullName;
  final String? phone;

  factory BookingPatient.fromJson(Map<String, dynamic> json) =>
      _$BookingPatientFromJson(json);
}

@JsonSerializable(createToJson: false)
class BookingAttachment {
  BookingAttachment({this.id, this.url, this.thumbUrl});

  final String? id;

  /// Short-lived signed URL (security doc A12): don't persist it.
  final String? url;
  final String? thumbUrl;

  factory BookingAttachment.fromJson(Map<String, dynamic> json) =>
      _$BookingAttachmentFromJson(json);
}

/// The Zoom room of an online visit.
@JsonSerializable(createToJson: false)
class BookingVideo {
  BookingVideo({
    this.status,
    this.canJoin = false,
    this.joinUrl,
    this.meetingId,
    this.password,
  });

  /// `waiting_doctor` (the rest is null then) | `opened`. For reading only:
  /// [canJoin] decides.
  final String? status;

  /// The server says when the room can be entered; never compute it here.
  final bool canJoin;
  final String? joinUrl;
  final String? meetingId;
  final String? password;

  /// What the Zoom SDK joins with: [meetingId], else the one in [joinUrl]
  /// (`https://zoom.us/j/<number>?pwd=...`). Null when neither has one.
  String? get meetingNumber {
    final id = (meetingId ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (RegExp(r'^\d+$').hasMatch(id)) return id;
    return RegExp(r'/(?:j|w|join)/(\d+)').firstMatch(joinUrl ?? '')?.group(1);
  }

  /// Empty for a room without one.
  String get passcode {
    final own = password ?? '';
    if (own.isNotEmpty) return own;
    return Uri.tryParse(joinUrl ?? '')?.queryParameters['pwd'] ?? '';
  }

  /// The room is open and the app knows how to enter it.
  bool get isOpen => canJoin && meetingNumber != null;

  factory BookingVideo.fromJson(Map<String, dynamic> json) =>
      _$BookingVideoFromJson(json);
}

/// One appointment, as the list, the detail and every write return it, so
/// a write's response replaces the cached copy without another request.
@JsonSerializable(createToJson: false)
class BookingAppointment {
  BookingAppointment({
    required this.id,
    this.code,
    this.status = BookingAppointmentStatus.unknown,
    this.statusLabel,
    this.mode,
    this.startAt,
    this.endAt,
    this.createdAt,
    this.updatedAt,
    this.clinic,
    this.branch,
    this.doctor,
    this.patient,
    this.note,
    this.attachments = const [],
    this.price = 0,
    this.paidAmount = 0,
    this.benefit,
    this.holdExpiresAt,
    this.canCancel = false,
    this.canReschedule = false,
    this.actionDeadline,
    this.actionLocked = false,
    this.cancelCode,
    this.cancelReasonCode,
    this.cancelReason,
    this.video,
    this.serverTime,
  });

  final String id;

  /// `DK-ddMMyy-nnn`.
  final String? code;
  @JsonKey(unknownEnumValue: BookingAppointmentStatus.unknown)
  final BookingAppointmentStatus status;

  /// Vietnamese only today; the app maps [status] to its own strings.
  final String? statusLabel;
  @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
  final BookingMode? mode;
  final String? startAt;
  final String? endAt;
  final String? createdAt;
  final String? updatedAt;
  final BookingAppointmentClinic? clinic;
  final BookingAppointmentBranch? branch;

  /// null = DiaB hasn't assigned a doctor yet.
  final BookingAppointmentDoctor? doctor;
  final BookingPatient? patient;
  final String? note;
  final List<BookingAttachment> attachments;

  /// What the user pays: 0 when [benefit] was used.
  final int price;
  final int paidAmount;

  /// The bundle benefit this visit used. Kept after a cancel or a no-show,
  /// though the use was given back.
  final BookingBenefit? benefit;

  /// Set while [BookingAppointmentStatus.waitingPayment].
  final String? holdExpiresAt;

  /// Computed by the server (2-hour rule); never recompute on the device.
  final bool canCancel;
  final bool canReschedule;
  final String? actionDeadline;

  /// Past [actionDeadline] and before the visit (confirmed or waiting):
  /// Đổi/Huỷ give way to "Liên hệ" (support sheet).
  final bool actionLocked;

  /// Cancelled only: `customer` | `hold_expired` | `staff`; may be null on
  /// old ones.
  final String? cancelCode;

  /// The `config.cancelReasons` code the customer picked.
  final String? cancelReasonCode;

  /// The customer's note, or the whole reason when there is no code.
  final String? cancelReason;

  /// Online visits only, once the server has made their room.
  final BookingVideo? video;
  final String? serverTime;

  factory BookingAppointment.fromJson(Map<String, dynamic> json) =>
      _$BookingAppointmentFromJson(json);
}

/// `GET appointments`: 20 per page, cursor-based.
@JsonSerializable(createToJson: false)
class BookingAppointmentPage {
  BookingAppointmentPage({
    this.items = const [],
    this.nextCursor,
    this.serverTime,
  });

  final List<BookingAppointment> items;

  /// null = last page.
  final String? nextCursor;
  final String? serverTime;

  BookingAppointmentPage copyWith({List<BookingAppointment>? items}) =>
      BookingAppointmentPage(
        items: items ?? this.items,
        nextCursor: nextCursor,
        serverTime: serverTime,
      );

  factory BookingAppointmentPage.fromJson(Map<String, dynamic> json) =>
      _$BookingAppointmentPageFromJson(json);
}
