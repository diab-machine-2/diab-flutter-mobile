import 'dart:io';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_benefit.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';

import 'booking_photo.dart';

export 'booking_photo.dart';

part 'booking_flow_state.dart';

/// Choices across the new booking flow (HF1 → HF5), provided at the flow's
/// root route. Each `selectX` drops the choices downstream of X (a new
/// clinic invalidates its branch, doctor and slot) and prefetches what the
/// next screen needs while the transition animates (plan rule 1).
class BookingFlowCubit extends Cubit<BookingFlowState> {
  BookingFlowCubit(
    this._repository, {
    BookingFlowState? initial,
    BookingPhotoEncoder encodePhoto = encodeBookingPhoto,
  })  : _encodePhoto = encodePhoto,
        super(initial ?? const BookingFlowState());

  final BookingRepository _repository;
  final BookingPhotoEncoder _encodePhoto;
  int _photoId = 0;

  /// For the step screens' own cubits (one repository per flow).
  BookingRepository get repository => _repository;

  /// Guards [_loadFlow] against an older answer landing after a newer one.
  int _flowRequest = 0;

  /// Same, for [loadBenefit].
  int _benefitRequest = 0;

  /// Past it the booking goes on without the answer, and the screen says so.
  static const _benefitWait = Duration(seconds: 10);

  /// Keys of sends whose outcome is unknown, by what they would book
  /// ([_bookingIdentity]). Going back and picking the same time again, or
  /// editing the note, must resend the same key or it could book twice.
  final Map<String, String> _unconfirmedKeys = {};

  /// Waits until the flow of the current choice is known, or [wait] is over:
  /// the previous flow (or the default steps) then decides.
  Future<void> flowSettled({Duration wait = const Duration(seconds: 5)}) async {
    if (!state.flowPending) return;
    // orElse: the user left the flow meanwhile.
    await stream
        .firstWhere((s) => !s.flowPending, orElse: () => state)
        .timeout(wait, onTimeout: () => state);
  }

  void selectMode(BookingMode mode) {
    if (mode == state.mode) return;
    emit(BookingFlowState(mode: mode));
    _loadFlow();
  }

  /// 3d "Khám tại phòng khám": the same need in [mode]. Everything after
  /// the need is dropped (an online clinic or doctor may not see patients
  /// in person); the note and photos are kept, nothing to retype.
  void switchModeKeepingNeed(BookingMode mode) {
    if (state.submitting) return;
    final specialty = state.specialty;
    emit(BookingFlowState(
      mode: mode,
      specialty: specialty,
      note: state.note,
      photos: state.photos,
      entrySpecialtyId: state.entrySpecialtyId,
    ));
    if (specialty != null) {
      _repository.prefetchClinics(specialtyId: specialty.id, mode: mode);
    }
    _loadFlow();
  }

  /// Opens the flow from an entry point. A specialty page passes
  /// [specialtyId], a clinic page [clinicId]: those steps are then skipped
  /// ([BookingFlowState.firstScreen]). Anything that cannot be resolved, or a
  /// clinic that does not offer [mode], is dropped and the user picks as
  /// usual. Reads the cache first, so a warm app opens without waiting.
  Future<void> start(
    BookingMode mode, {
    String? specialtyId,
    String? clinicId,
  }) async {
    emit(BookingFlowState(mode: mode));
    final specialty = specialtyId == null
        ? null
        : await _resolveSpecialty((s) => s.id == specialtyId, mode);
    final clinic =
        clinicId == null ? null : await _resolveClinic(clinicId, mode);
    if (isClosed) return;
    emit(BookingFlowState(
      mode: mode,
      specialty: specialty,
      clinic: clinic,
      entrySpecialtyId: specialty?.id,
      entryClinicId: clinic?.id,
    ));
    await _loadFlow();
    if (isClosed) return;
    if (clinic != null) {
      if (!state.needsBranch) _prefetchAfterPlace();
    } else if (specialty != null) {
      _repository.prefetchClinics(specialtyId: specialty.id, mode: mode);
    }
  }

  void selectSpecialty(BookingSpecialty specialty) {
    // A clinic fixed by the entry point survives a new need when it treats
    // it (or lists no specialties); anything else starts over from HF2.
    final entryClinic = state.clinic != null &&
            state.clinic!.id == state.entryClinicId &&
            _clinicTreats(state.clinic!, specialty.id)
        ? state.clinic
        : null;
    emit(state.copyWith(
      specialty: specialty,
      clinic: entryClinic,
      branch: entryClinic == null ? null : state.branch,
      doctor: null,
      letDiabChoose: false,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
      entryClinicId: entryClinic?.id,
    ));
    if (entryClinic == null) {
      _repository.prefetchClinics(specialtyId: specialty.id, mode: state.mode);
    }
    _loadFlow();
  }

  void selectClinic(BookingClinic clinic) {
    emit(state.copyWith(
      clinic: clinic,
      branch: null,
      doctor: null,
      letDiabChoose: false,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
      entryClinicId: clinic.id == state.entryClinicId ? clinic.id : null,
    ));
    _loadFlow();
    // Online, or an offline clinic without branches (2j): the place is
    // settled, warm the next step now.
    if (!state.needsBranch) _prefetchAfterPlace();
  }

  /// "Sửa" / pen icon on HF5: start again from the clinic/branch step.
  /// The need, the note and the photos are kept (nothing to retype); the
  /// clinic, branch, doctor and time are dropped, and so is a clinic fixed
  /// by the entry point, so the user can pick another one.
  void restartFromPlace() {
    if (state.submitting) return;
    final specialtyId = state.specialty?.id;
    emit(state.copyWith(
      clinic: null,
      branch: null,
      doctor: null,
      letDiabChoose: false,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
      entryClinicId: null,
    ));
    _repository.prefetchClinics(specialtyId: specialtyId, mode: state.mode);
    _loadFlow();
  }

  void selectBranch(BookingBranch branch) {
    emit(state.copyWith(
      branch: branch,
      doctor: null,
      letDiabChoose: false,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
    ));
    _prefetchAfterPlace();
  }

  void selectDoctor(BookingDoctor doctor) {
    emit(state.copyWith(
      doctor: doctor,
      letDiabChoose: false,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
    ));
    _prefetchSlots();
  }

  /// "Để DiaB chọn": no doctor; slots across the clinic's doctors.
  void letDiabChoose() {
    emit(state.copyWith(
      doctor: null,
      letDiabChoose: true,
      slot: null,
      slotPrice: null,
      idempotencyKey: null,
      booked: false,
    ));
    _prefetchSlots();
  }

  void selectSlot(BookingSlot slot, {int? price}) => emit(state.copyWith(
        slot: slot,
        slotPrice: price,
        idempotencyKey: null,
        booked: false,
      ));

  void setNote(String note) {
    if (note == state.note) return;
    emit(state.copyWith(note: note, idempotencyKey: null));
  }

  BookingConfig get _config =>
      _repository.cachedBootstrap?.config ?? BookingConfig();

  /// How many more photos fit; one that failed takes no place (4e: "2/5").
  int get photoRoom {
    final kept = state.photos.where((p) => !p.hasFailed).length;
    return max(0, _config.maxImages - kept);
  }

  /// Adds the picked files and uploads them right away, so HF5 has nothing
  /// to wait for. Files over the limit are dropped.
  void addPhotos(List<String> paths) {
    final added = [
      for (final path in paths.take(photoRoom))
        BookingPhoto(id: ++_photoId, path: path),
    ];
    if (added.isEmpty) return;
    emit(state.copyWith(photos: [...state.photos, ...added]));
    for (final photo in added) {
      _upload(photo);
    }
  }

  void retryPhoto(int id) {
    final photo = _photo(id);
    if (photo == null || photo.status != BookingPhotoStatus.failed) return;
    if (photoRoom == 0) return;
    _replacePhoto(photo.copyWith(
        status: BookingPhotoStatus.uploading, progress: 0));
    _upload(photo);
  }

  /// Also drops an upload under way: its answer finds no photo.
  void removePhoto(int id) => emit(state.copyWith(
        photos: [
          for (final p in state.photos)
            if (p.id != id) p,
        ],
        idempotencyKey: null,
      ));

  BookingPhoto? _photo(int id) =>
      state.photos.where((p) => p.id == id).firstOrNull;

  void _replacePhoto(BookingPhoto photo) {
    if (isClosed || _photo(photo.id) == null) return;
    emit(state.copyWith(
      photos: [
        for (final p in state.photos)
          if (p.id == photo.id) photo else p,
      ],
      // Only an uploaded photo changes what the booking sends.
      idempotencyKey: photo.isDone ? null : state.idempotencyKey,
    ));
  }

  Future<void> _upload(BookingPhoto photo) async {
    final path = await _encodePhoto(photo.path);
    if (isClosed || _photo(photo.id) == null) return;
    int size;
    try {
      size = await File(path).length();
    } catch (_) {
      _replacePhoto(photo.copyWith(status: BookingPhotoStatus.failed));
      return;
    }
    if (size > _config.maxImageSizeMb * 1024 * 1024) {
      _replacePhoto(photo.copyWith(status: BookingPhotoStatus.tooLarge));
      return;
    }
    final result = await _repository.uploadPhoto(path, onProgress: (progress) {
      final current = isClosed ? null : _photo(photo.id);
      // One emit per percent is plenty for the ring.
      if (current == null || !current.isUploading) return;
      if ((progress - current.progress).abs() < 0.01) return;
      _replacePhoto(current.copyWith(progress: progress));
    });
    _replacePhoto(switch (result) {
      BookingSuccess(:final data) => photo.copyWith(
          status: BookingPhotoStatus.done, progress: 1, url: data),
      BookingError(:final failure) => photo.copyWith(
          status: failure.statusCode == 413
              ? BookingPhotoStatus.tooLarge
              : BookingPhotoStatus.failed),
    });
  }

  /// Asks whether the bundle pays for the current choice, whichever way the
  /// user came in. Called when leaving HF3, so HF5 usually has the answer.
  Future<void> loadBenefit() async {
    final clinic = state.clinic;
    final mode = state.mode;
    if (clinic == null || mode == null) return;
    final request = ++_benefitRequest;
    emit(state.copyWith(
        benefit: null, benefitPending: true, benefitFailed: false));
    final result = await _repository
        .benefit(
          clinicId: clinic.id,
          mode: mode,
          specialtyId: state.specialty?.id,
          doctorId: state.doctor?.id,
        )
        .timeout(_benefitWait,
            onTimeout: () => const BookingError(
                BookingFailure(kind: BookingFailureKind.timeout)));
    if (isClosed || request != _benefitRequest) return;
    final failure = result.failureOrNull;
    emit(state.copyWith(
      benefit: result.dataOrNull,
      benefitPending: false,
      // 404: a server without benefits, nothing to tell the user.
      benefitFailed: failure != null && failure.statusCode != 404,
      idempotencyKey: null,
    ));
  }

  /// "Không dùng quyền lợi" / "Dùng quyền lợi" on HF5.
  void declineBenefit(bool declines) => emit(
      state.copyWith(declinesBenefit: declines, idempotencyKey: null));

  /// After `booking_benefit_unavailable`: the visit costs its full price.
  void benefitLost(BookingFailure failure) => emit(state.copyWith(
        benefit: BookingBenefitQuote(
            reason: failure.data?['reason'] as String?),
        slotPrice: failure.newPrice ?? state.displayPrice,
        idempotencyKey: null,
      ));

  /// Key for `POST appointments`: made on the first tap, the same on every
  /// resend until a choice changes.
  String idempotencyKeyForSubmit() {
    final existing = state.idempotencyKey;
    if (existing != null) return existing;
    final key = newIdempotencyKey();
    emit(state.copyWith(idempotencyKey: key));
    return key;
  }

  /// Body of `POST appointments` for the current choice; null when
  /// something required is missing ([BookingFlowState.canSubmit]).
  CreateBookingAppointmentRequest? buildCreateRequest(
      {String? fullName, String? phone}) {
    final s = state;
    if (!s.canSubmit) return null;
    final note = s.note.trim();
    return CreateBookingAppointmentRequest(
      clinicId: s.clinic!.id,
      mode: s.mode!.apiValue,
      startAt: s.slot!.startAt,
      // A clinic whose flow skips the branch pick books at the slot's branch;
      // a clinic without branches (2j) books without one.
      branchId: s.mode == BookingMode.offline && s.clinic!.branches.isNotEmpty
          ? s.branch?.id ?? s.slot!.branchId
          : null,
      doctorId: s.doctor?.id,
      specialtyId: s.specialty?.id,
      note: note.isEmpty ? null : note,
      photoUrls: s.photoUrls.isEmpty ? null : s.photoUrls,
      expectedPrice: s.payablePrice,
      useBenefit: s.usesBenefit ? true : null,
      fullName: fullName,
      phone: phone,
    );
  }

  /// After `booking_price_changed`: take the new price, keep the rest.
  void acceptNewPrice(int price) =>
      emit(state.copyWith(slotPrice: price, idempotencyKey: null));

  /// "Đặt lịch" on HF5. Returns null without a request when one is already
  /// in flight (double tap, 5d) or the choice is incomplete. While it runs
  /// [BookingFlowState.submitting] is true: the button shows a spinner and
  /// back is ignored. On `booking_slot_taken` (5c) the time is cleared so
  /// the user picks another; the screen decides where to go from the result.
  /// Once booked the choice is locked ([BookingFlowState.booked]) and its key
  /// dropped. When the outcome is unknown the key is remembered for that
  /// booking, so a resend can't book twice; the server then answers with the
  /// first appointment, including its first note.
  Future<BookingResult<BookingAppointment>?> submit(
      {String? fullName, String? phone}) async {
    if (state.submitting) return null;
    final request = buildCreateRequest(fullName: fullName, phone: phone);
    if (request == null) return null;
    final identity = _bookingIdentity(request);
    final key = _unconfirmedKeys[identity] ?? idempotencyKeyForSubmit();
    emit(state.copyWith(submitting: true, idempotencyKey: key));
    final result =
        await _repository.createAppointment(request, idempotencyKey: key);
    if (isClosed) return result;
    if (result.failureOrNull?.isOutcomeUnknown == true) {
      _unconfirmedKeys[identity] = key;
    } else {
      _unconfirmedKeys.remove(identity);
    }
    if (result.failureOrNull?.code == BookingFailure.slotTaken) {
      emit(state.copyWith(
          submitting: false,
          slot: null,
          slotPrice: null,
          idempotencyKey: null));
    } else if (result is BookingSuccess<BookingAppointment>) {
      emit(state.copyWith(
          submitting: false, booked: true, idempotencyKey: null));
    } else {
      emit(state.copyWith(submitting: false));
    }
    return result;
  }

  /// The hold of a booked time ran out unpaid: nothing is booked any more,
  /// the user picks a time again. The place, note and photos are kept.
  void releaseTime() => emit(state.copyWith(
        slot: null,
        slotPrice: null,
        idempotencyKey: null,
        booked: false,
      ));

  static String _bookingIdentity(CreateBookingAppointmentRequest r) => [
        r.mode,
        r.clinicId,
        r.branchId,
        r.doctorId,
        r.specialtyId,
        r.startAt,
      ].join('|');

  Future<BookingSpecialty?> _resolveSpecialty(
      bool Function(BookingSpecialty) test, BookingMode mode) async {
    BookingSpecialty? find(List<BookingSpecialty>? list) {
      for (final s in list ?? const <BookingSpecialty>[]) {
        if (test(s)) return s;
      }
      return null;
    }

    final cached = find(_repository.cachedBootstrap?.specialties);
    if (cached != null) return cached;
    final result = await _repository.specialties(mode: mode);
    return find(result.dataOrNull);
  }

  Future<BookingClinic?> _resolveClinic(String id, BookingMode mode) async {
    final clinic =
        _repository.peekClinic(id) ?? (await _repository.clinic(id)).dataOrNull;
    if (clinic == null) return null;
    final offers = mode == BookingMode.online
        ? clinic.supportsOnline
        : clinic.supportsOffline;
    return offers ? clinic : null;
  }

  static bool _clinicTreats(BookingClinic clinic, String specialtyId) =>
      clinic.specialties.isEmpty ||
      clinic.specialties.any((s) => s.id == specialtyId);

  /// Place chosen (online clinic, or offline branch): warm the doctor list,
  /// or the slots straight away when the flow skips the doctor step.
  void _prefetchAfterPlace() {
    final clinic = state.clinic;
    if (clinic == null) return;
    final skipsDoctor =
        state.flow?.skipsDoctor == true || !clinic.allowChooseDoctor;
    if (skipsDoctor) {
      _prefetchSlots();
    } else {
      _repository.prefetchDoctors(
        clinicId: clinic.id,
        mode: state.mode,
        branchId: state.branch?.id,
      );
    }
  }

  void _prefetchSlots() {
    final query = state.slotQuery;
    if (query != null) _repository.prefetchSlots(query);
  }

  /// Loads the flow configuration for the current mode / specialty /
  /// clinic. Shows the cached copy at once; ignores late answers.
  Future<void> _loadFlow() async {
    final request = ++_flowRequest;
    final mode = state.mode;
    final specialtyId = state.specialty?.id;
    final clinicId = state.clinic?.id;
    final cached = _repository.peekFlow(
        mode: mode, specialtyId: specialtyId, clinicId: clinicId);
    emit(cached != null
        ? state.copyWith(
            flow: cached, flowPending: _mustSettleClinic(cached))
        : state.copyWith(flowPending: true));

    final result = await _repository.flow(
        mode: mode, specialtyId: specialtyId, clinicId: clinicId);
    if (isClosed || request != _flowRequest) return;
    if (result case BookingSuccess(:final data) when _mustSettleClinic(data)) {
      emit(state.copyWith(flow: data, flowPending: true));
      final settled = await _settleClinic(data);
      if (isClosed || request != _flowRequest) return;
      if (settled != null) {
        // Loads that clinic's flow, which clears flowPending.
        selectClinic(settled);
      } else {
        // Several clinics: the user picks on HF2 (steps adds it back).
        emit(state.copyWith(flowPending: false));
      }
      return;
    }
    emit(switch (result) {
      BookingSuccess(:final data) =>
        state.copyWith(flow: data, flowPending: false),
      _ => state.copyWith(flowPending: false),
    });
    // On failure keep the previous flow / defaults: the server still
    // validates the booking (booking_invalid) when it is submitted.
    _settleBranch();
  }

  /// Offline, the server skipped the branch pick and named the one open
  /// branch (`flow.branchId`): book there without asking.
  void _settleBranch() {
    final id = state.flow?.branchId;
    if (id == null ||
        state.mode != BookingMode.offline ||
        state.branch != null ||
        (state.flow?.orderedSteps.contains(BookingStep.branch) ?? true)) {
      return;
    }
    final branch =
        state.clinic?.branches.where((b) => b.id == id).firstOrNull;
    if (branch != null) selectBranch(branch);
  }

  /// The server skipped the clinic pick and none is chosen yet.
  bool _mustSettleClinic(BookingFlow flow) =>
      flow.skipsClinic && state.clinic == null && state.specialty != null;

  /// The clinic to book at when the server skipped the clinic pick (portal
  /// CH2: the need has one clinic): the flow's `clinicId`, else the need's
  /// only clinic for this mode; null when there are several.
  Future<BookingClinic?> _settleClinic(BookingFlow flow) async {
    final mode = state.mode;
    if (mode == null) return null;
    final id = flow.clinicId;
    if (id != null) return _resolveClinic(id, mode);
    final result = await _repository.clinics(
        specialtyId: state.specialty?.id, mode: mode);
    final clinics = result.dataOrNull ?? const <BookingClinic>[];
    return clinics.length == 1 ? clinics.single : null;
  }
}

/// Random UUID v4 for `Idempotency-Key` (no `uuid` dependency needed).
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
