part of 'booking_flow_cubit.dart';

const Object _unset = Object();

/// Everything the user picked across the booking flow. One value object,
/// not a sealed Loading/Success state: the flow itself never loads (each
/// screen's own cubit does), it only accumulates choices. HF5 (review) is
/// built from this alone.
class BookingFlowState extends Equatable {
  const BookingFlowState({
    this.mode,
    this.specialty,
    this.clinic,
    this.branch,
    this.doctor,
    this.letDiabChoose = false,
    this.slot,
    this.slotPrice,
    this.note = '',
    this.photos = const [],
    this.flow,
    this.idempotencyKey,
    this.entrySpecialtyId,
    this.entryClinicId,
    this.submitting = false,
    this.booked = false,
    this.flowPending = false,
    this.benefit,
    this.benefitPending = false,
    this.benefitFailed = false,
    this.declinesBenefit = false,
  });

  final BookingMode? mode;
  final BookingSpecialty? specialty;
  final BookingClinic? clinic;

  /// Offline only.
  final BookingBranch? branch;

  /// null with [letDiabChoose] = "Để DiaB chọn"; null without it = not
  /// chosen yet (or the flow skips the doctor step).
  final BookingDoctor? doctor;
  final bool letDiabChoose;
  final BookingSlot? slot;

  /// Price from the slots response the [slot] came from (HF5, expectedPrice).
  final int? slotPrice;
  final String note;

  /// Photos of HF4 in the order picked, uploaded or not.
  final List<BookingPhoto> photos;

  /// Server flow configuration for the current choice; null until loaded.
  final BookingFlow? flow;

  /// Made on the first "Đặt lịch" tap and reused on every resend; cleared
  /// whenever a choice changes, since that is a different booking.
  final String? idempotencyKey;

  /// Choices made by the entry point (a specialty or clinic page), whose
  /// steps the flow skips while they still hold (HF1 note: "Vào từ trang
  /// chuyên khoa hoặc phòng khám: bước đã biết tự bỏ qua").
  final String? entrySpecialtyId;
  final String? entryClinicId;

  /// `POST appointments` in flight: the button is locked and back is
  /// ignored (5d: "chặn bấm lặp và thoát nhầm").
  final bool submitting;

  /// This choice is already booked: it can't be sent again and leaving
  /// loses nothing. Picking a place, doctor or time starts a new booking.
  final bool booked;

  /// The server's flow for the current choice is still on its way and
  /// [flow] is the previous one: a step that depends on it waits.
  final bool flowPending;

  /// Whether the bundle pays for this visit; null until asked
  /// ([BookingFlowCubit.loadBenefit]).
  final BookingBenefitQuote? benefit;

  /// The answer is on its way: the price is not known yet.
  final bool benefitPending;

  /// The server could not be asked. The visit then costs its full price,
  /// which the user must be told rather than find out later.
  final bool benefitFailed;

  /// "Không dùng quyền lợi": pay as usual and keep the use.
  final bool declinesBenefit;

  bool get usesBenefit => !declinesBenefit && (benefit?.covered ?? false);

  /// What this booking costs the user.
  int? get payablePrice => usesBenefit ? benefit!.payableAmount : displayPrice;

  /// Offline with a clinic that has branches, unless the server's flow skips
  /// the branch pick (`chooseBranch: false`, the slot then carries it). A
  /// clinic without branches skips the pick too (2j) and books without one.
  bool get needsBranch =>
      mode == BookingMode.offline &&
      (clinic?.branches.isNotEmpty ?? false) &&
      flow?.chooseBranch != false;

  /// Something the user would lose by leaving the flow (screen 10:
  /// "Xác nhận thoát khi đang nhập dở"). Going back a step keeps it all.
  bool get hasInput =>
      !booked &&
      (slot != null || note.trim().isNotEmpty || photos.isNotEmpty);

  /// What the booking sends: the uploaded photos only.
  List<String> get photoUrls => [
        for (final p in photos)
          if (p.isDone && p.url != null) p.url!,
      ];

  bool get isUploadingPhotos => photos.any((p) => p.isUploading);

  /// Whether [step] was answered by the entry point and can be skipped.
  bool _answeredByEntry(BookingStep step) {
    switch (step) {
      case BookingStep.need:
        return entrySpecialtyId != null && specialty?.id == entrySpecialtyId;
      case BookingStep.clinic:
        // An offline clinic with branches still shows HF2 for the branch.
        return entryClinicId != null &&
            clinic?.id == entryClinicId &&
            (!needsBranch || branch != null);
      default:
        return false;
    }
  }

  /// Whether [step] opens a screen in [list]. HF2 hosts the branch pick
  /// (HF2b): when the server skips the clinic pick but keeps the branch
  /// pick, `branch` is the step that shows HF2, with the one clinic open.
  /// The payment step is skipped when the visit is free (BE doc 22/12:
  /// "Giá khám 0đ thì app bỏ qua bước").
  bool _isScreen(BookingStep step, List<BookingStep> list) =>
      (step.isScreen && !(step == BookingStep.payment && payablePrice == 0)) ||
      (step == BookingStep.branch &&
          !list.contains(BookingStep.clinic) &&
          needsBranch);

  /// The first screen to show: the first one the entry did not answer.
  BookingStep get firstScreen {
    final list = steps;
    for (final step in list) {
      if (_isScreen(step, list) && !_answeredByEntry(step)) return step;
    }
    return BookingStep.need;
  }

  /// Steps in order: the server's (the app adds none, HF1 note: "app không
  /// viết cứng thứ tự bước"), or a full default until it answers.
  List<BookingStep> get steps {
    final fromServer = flow?.orderedSteps ?? const <BookingStep>[];
    if (fromServer.isNotEmpty) {
      // A skipped clinic pick needs a clinic settled for the user:
      // [BookingFlowCubit] takes the flow's `clinicId` or the need's only
      // clinic before the next screen opens.
      if (fromServer.contains(BookingStep.clinic) || clinic != null) {
        return fromServer;
      }
      // No clinic settled: the server's `clinicId` did not resolve (or an
      // older server sent no "clinic" step without one). Rather than a
      // booking without a clinic, the user picks on HF2, before the
      // location prompt and the branch pick.
      final at = fromServer.indexWhere(
          (s) => s == BookingStep.location || s == BookingStep.branch);
      final needAt = fromServer.indexOf(BookingStep.need);
      return [...fromServer]
        ..insert(at >= 0 ? at : needAt + 1, BookingStep.clinic);
    }
    return [
      BookingStep.need,
      if (mode == BookingMode.offline) BookingStep.location,
      BookingStep.clinic,
      if (mode == BookingMode.offline) BookingStep.branch,
      BookingStep.doctor,
      BookingStep.time,
      BookingStep.reason,
      BookingStep.review,
      if (mode == BookingMode.online) BookingStep.payment,
    ];
  }

  /// The next screen after [current], or null at the end. Skips steps that
  /// are not screens (`location`, `branch`: both live on HF2) and steps the
  /// entry point already answered. HF2 asks with `clinic`; when the server
  /// skipped that step, HF2 was the branch pick or, opened by "Sửa", comes
  /// right after the need (ID-60).
  BookingStep? stepAfter(BookingStep current) {
    final list = steps;
    var at = list.indexOf(current);
    if (at < 0 && current == BookingStep.clinic) {
      at = list.indexOf(BookingStep.branch);
      if (at < 0) at = list.indexOf(BookingStep.need);
    }
    if (at < 0) return null;
    for (var i = at + 1; i < list.length; i++) {
      if (_isScreen(list[i], list) && !_answeredByEntry(list[i])) {
        return list[i];
      }
    }
    return null;
  }

  /// Request for `GET slots` with the current choice; null until a clinic
  /// and mode are chosen.
  BookingSlotQuery? get slotQuery {
    final m = mode;
    final c = clinic;
    if (m == null || c == null) return null;
    return BookingSlotQuery(
      clinicId: c.id,
      mode: m,
      branchId: m == BookingMode.offline ? branch?.id : null,
      doctorId: doctor?.id,
    );
  }

  /// Price without the bundle's benefit, also before a slot is chosen.
  int? get displayPrice {
    if (slotPrice != null) return slotPrice;
    final m = mode;
    final d = doctor;
    if (m != null && d != null) return d.priceFor(m);
    return clinic?.basePrice;
  }

  bool get canSubmit =>
      !booked &&
      !benefitPending &&
      mode != null &&
      clinic != null &&
      slot != null &&
      (!needsBranch || branch != null) &&
      !(flow?.reasonRequired == true && note.trim().isEmpty);

  BookingFlowState copyWith({
    Object? mode = _unset,
    Object? specialty = _unset,
    Object? clinic = _unset,
    Object? branch = _unset,
    Object? doctor = _unset,
    bool? letDiabChoose,
    Object? slot = _unset,
    Object? slotPrice = _unset,
    String? note,
    List<BookingPhoto>? photos,
    Object? flow = _unset,
    Object? idempotencyKey = _unset,
    Object? entrySpecialtyId = _unset,
    Object? entryClinicId = _unset,
    bool? submitting,
    bool? booked,
    bool? flowPending,
    Object? benefit = _unset,
    bool? benefitPending,
    bool? benefitFailed,
    bool? declinesBenefit,
  }) =>
      BookingFlowState(
        mode: identical(mode, _unset) ? this.mode : mode as BookingMode?,
        specialty: identical(specialty, _unset)
            ? this.specialty
            : specialty as BookingSpecialty?,
        clinic:
            identical(clinic, _unset) ? this.clinic : clinic as BookingClinic?,
        branch:
            identical(branch, _unset) ? this.branch : branch as BookingBranch?,
        doctor:
            identical(doctor, _unset) ? this.doctor : doctor as BookingDoctor?,
        letDiabChoose: letDiabChoose ?? this.letDiabChoose,
        slot: identical(slot, _unset) ? this.slot : slot as BookingSlot?,
        slotPrice:
            identical(slotPrice, _unset) ? this.slotPrice : slotPrice as int?,
        note: note ?? this.note,
        photos: photos ?? this.photos,
        flow: identical(flow, _unset) ? this.flow : flow as BookingFlow?,
        idempotencyKey: identical(idempotencyKey, _unset)
            ? this.idempotencyKey
            : idempotencyKey as String?,
        entrySpecialtyId: identical(entrySpecialtyId, _unset)
            ? this.entrySpecialtyId
            : entrySpecialtyId as String?,
        entryClinicId: identical(entryClinicId, _unset)
            ? this.entryClinicId
            : entryClinicId as String?,
        submitting: submitting ?? this.submitting,
        booked: booked ?? this.booked,
        flowPending: flowPending ?? this.flowPending,
        benefit: identical(benefit, _unset)
            ? this.benefit
            : benefit as BookingBenefitQuote?,
        benefitPending: benefitPending ?? this.benefitPending,
        benefitFailed: benefitFailed ?? this.benefitFailed,
        declinesBenefit: declinesBenefit ?? this.declinesBenefit,
      );

  @override
  List<Object?> get props => [
        mode,
        specialty?.id,
        clinic?.id,
        branch?.id,
        doctor?.id,
        letDiabChoose,
        slot?.startAt,
        slotPrice,
        note,
        photos,
        flow,
        idempotencyKey,
        entrySpecialtyId,
        entryClinicId,
        submitting,
        booked,
        flowPending,
        benefit,
        benefitPending,
        benefitFailed,
        declinesBenefit,
      ];
}
