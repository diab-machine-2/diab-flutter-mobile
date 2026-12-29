import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';

/// Mock that records the keys sent and can lose the answer of a booking the
/// server did make.
class _RecordingSource extends BookingMockSource {
  _RecordingSource() : super(latency: Duration.zero);

  final List<String> keys = [];
  final Set<String> bookedIds = {};
  bool loseNextAnswer = false;

  @override
  Future<dynamic> createAppointment(
      String idempotencyKey, CreateBookingAppointmentRequest body) async {
    keys.add(idempotencyKey);
    final answer = await super.createAppointment(idempotencyKey, body);
    bookedIds.add((answer['data'] ?? answer)['id'] as String);
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw const HttpException('Connection closed before full header');
    }
    return answer;
  }
}

/// Mock whose flow never has the "clinic" step, as dev sent on 2026-12-21.
class _NoClinicStepSource extends BookingMockSource {
  _NoClinicStepSource() : super(latency: Duration.zero);

  @override
  Future<dynamic> flow(
      {String? mode, String? specialtyId, String? clinicId}) async {
    final answer = await super
        .flow(mode: mode, specialtyId: specialtyId, clinicId: clinicId);
    final data = (answer['data'] ?? answer) as Map;
    data['steps'] = [
      for (final s in data['steps'] as List)
        if (s != 'clinic') s,
    ];
    return answer;
  }
}

/// Mock answering like the 22/12 BE doc when the server picks for the
/// user: no "clinic" nor "branch" step, with `clinicId` and `branchId`.
class _ServerPicksSource extends BookingMockSource {
  _ServerPicksSource() : super(latency: Duration.zero);

  @override
  Future<dynamic> flow(
      {String? mode, String? specialtyId, String? clinicId}) async {
    final answer = await super
        .flow(mode: mode, specialtyId: specialtyId, clinicId: clinicId);
    final data = (answer['data'] ?? answer) as Map;
    data['steps'] = [
      for (final s in data['steps'] as List)
        if (s != 'clinic' && s != 'branch') s,
    ];
    data['chooseClinic'] = false;
    data['chooseBranch'] = false;
    data['clinicId'] = 'cl-weight';
    data['branchId'] = mode == 'offline' ? 'br-q7' : null;
    return answer;
  }
}

void main() {
  late BookingRepository repo;
  late BookingFlowCubit cubit;

  final specialty = BookingSpecialty(id: 'sp-diabetes', name: 'ĐTĐ');
  final clinic = BookingClinic(
    id: 'cl-weight',
    supportsOffline: true,
    basePrice: 500000,
    branches: [BookingBranch(id: 'br-q2')],
  );
  final doctor = BookingDoctor(id: 'dr-ha', offlinePrice: 520000);
  final slot = BookingSlot(
      startAt: '2026-12-16T08:00:00+07:00', available: true, branchId: 'br-q2');

  setUp(() {
    repo = BookingRepository(
      source: BookingMockSource(latency: Duration.zero),
      disk: MemoryBookingDiskCache(),
    );
    cubit = BookingFlowCubit(repo);
  });

  tearDown(() => cubit.close());

  void pickUpToSlot() {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectSpecialty(specialty)
      ..selectClinic(clinic)
      ..selectBranch(clinic.branches.first)
      ..selectDoctor(doctor)
      ..selectSlot(slot, price: 520000);
  }

  test('a new clinic drops branch, doctor and slot', () {
    pickUpToSlot();
    cubit.selectClinic(BookingClinic(id: 'cl-endo'));
    final s = cubit.state;
    expect(s.clinic?.id, 'cl-endo');
    expect(s.branch, isNull);
    expect(s.doctor, isNull);
    expect(s.slot, isNull);
    expect(s.specialty?.id, 'sp-diabetes');
  });

  test('a new mode starts over', () {
    pickUpToSlot();
    cubit.selectMode(BookingMode.online);
    expect(cubit.state.specialty, isNull);
    expect(cubit.state.clinic, isNull);
  });

  test('Idempotency-Key is stable across resends, renewed on change', () {
    pickUpToSlot();
    final first = cubit.idempotencyKeyForSubmit();
    expect(cubit.idempotencyKeyForSubmit(), first);
    expect(
        first,
        matches(RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));

    cubit.setNote('Đường huyết sáng cao');
    expect(cubit.state.idempotencyKey, isNull);
    expect(cubit.idempotencyKeyForSubmit(), isNot(first));
  });

  test('builds the create request from the choices', () {
    pickUpToSlot();
    cubit.setNote('  Đau đầu  ');
    final request = cubit.buildCreateRequest()!;
    expect(request.toJson(), {
      'clinicId': 'cl-weight',
      'mode': 'offline',
      'startAt': '2026-12-16T08:00:00+07:00',
      'branchId': 'br-q2',
      'doctorId': 'dr-ha',
      'specialtyId': 'sp-diabetes',
      'note': 'Đau đầu',
      'expectedPrice': 520000,
    });
  });

  test('no request while an offline booking has no branch', () {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectClinic(clinic)
      ..selectSlot(slot);
    expect(cubit.buildCreateRequest(), isNull);
  });

  test('"Để DiaB chọn" sends no doctor and uses the clinic price', () {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectClinic(clinic)
      ..selectBranch(clinic.branches.first)
      ..letDiabChoose();
    expect(cubit.state.slotQuery?.doctorId, isNull);
    expect(cubit.state.displayPrice, 500000);
  });

  test('offline: location prompt and branch pick live on the clinic screen',
      () {
    cubit.selectMode(BookingMode.offline);
    expect(cubit.state.steps, contains(BookingStep.location));
    expect(cubit.state.stepAfter(BookingStep.need), BookingStep.clinic);
    expect(cubit.state.stepAfter(BookingStep.clinic), BookingStep.doctor);
  });

  group('entry point (HF1: known steps are skipped)', () {
    test('from a specialty page: starts at the clinic step', () async {
      await cubit.start(BookingMode.online, specialtyId: 'sp-diabetes');
      expect(cubit.state.specialty?.id, 'sp-diabetes');
      expect(cubit.state.firstScreen, BookingStep.clinic);
    });

    test('ID-45: from a benefit, the need is found by its name', () async {
      await cubit.start(BookingMode.online,
          specialtyNames: ['Không có', 'Khám  ĐÁI tháo đường']);
      expect(cubit.state.specialty?.id, 'sp-diabetes');
      expect(cubit.state.firstScreen, BookingStep.clinic);
    });

    test('ID-45: a name that is only alike leaves the pick to the user',
        () async {
      await cubit.start(BookingMode.online,
          specialtyNames: ['Đái tháo đường khác', '']);
      expect(cubit.state.specialty, isNull);
      expect(cubit.state.firstScreen, BookingStep.need);
    });

    test('from an online clinic page: need, then straight past the clinic',
        () async {
      await cubit.start(BookingMode.online, clinicId: 'cl-weight');
      expect(cubit.state.firstScreen, BookingStep.need);
      cubit.selectSpecialty(specialty);
      expect(cubit.state.clinic?.id, 'cl-weight',
          reason: 'kept: it treats ĐTĐ');
      expect(cubit.state.stepAfter(BookingStep.need), BookingStep.doctor);
    });

    test('from an offline clinic with branches: HF2 still shows for the branch',
        () async {
      await cubit.start(BookingMode.offline,
          specialtyId: 'sp-diabetes', clinicId: 'cl-weight');
      expect(cubit.state.firstScreen, BookingStep.clinic);
      cubit.selectBranch(cubit.state.clinic!.branches.first);
      expect(cubit.state.stepAfter(BookingStep.need), BookingStep.doctor);
    });

    test('a clinic that does not offer the mode, or an unknown id, is dropped',
        () async {
      await cubit.start(BookingMode.offline,
          specialtyId: 'nope', clinicId: 'cl-endo');
      expect(cubit.state.specialty, isNull);
      expect(cubit.state.clinic, isNull);
      expect(cubit.state.firstScreen, BookingStep.need);
    });

    test('picking another clinic drops the entry skip', () async {
      await cubit.start(BookingMode.online, clinicId: 'cl-weight');
      cubit.selectClinic(BookingClinic(id: 'cl-endo'));
      expect(cubit.state.entryClinicId, isNull);
    });
  });

  test('"Sửa" on HF5 starts again from the clinic, keeping need and note', () {
    pickUpToSlot();
    cubit.setNote('Đau đầu');
    cubit.restartFromPlace();
    final s = cubit.state;
    expect(s.specialty?.id, 'sp-diabetes');
    expect(s.note, 'Đau đầu');
    expect(s.clinic, isNull);
    expect(s.branch, isNull);
    expect(s.doctor, isNull);
    expect(s.slot, isNull);
  });

  test('2j: an offline clinic without branches books without branchId', () {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectClinic(BookingClinic(id: 'cl-solo', supportsOffline: true))
      ..selectSlot(slot);
    expect(cubit.state.needsBranch, isFalse);
    final request = cubit.buildCreateRequest()!;
    expect(request.toJson().containsKey('branchId'), isFalse);
  });

  test('chooseBranch false: no branch pick, books at the slot branch', () {
    final noPick = BookingFlowCubit(
      repo,
      initial: BookingFlowState(
        mode: BookingMode.offline,
        clinic: clinic,
        flow: BookingFlow(chooseBranch: false),
      ),
    );
    addTearDown(noPick.close);
    expect(noPick.state.needsBranch, isFalse);
    noPick.selectSlot(slot);
    expect(noPick.buildCreateRequest()!.toJson()['branchId'], 'br-q2');
  });

  test('offline with branches waits for the branch pick', () {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectClinic(clinic);
    expect(cubit.state.needsBranch, isTrue);
  });

  test('flowPending while the flow of a new pick is on its way', () async {
    final slow = BookingFlowCubit(BookingRepository(
      source: BookingMockSource(latency: const Duration(milliseconds: 50)),
      disk: MemoryBookingDiskCache(),
    ));
    addTearDown(slow.close);
    slow
      ..selectMode(BookingMode.offline)
      ..selectClinic(clinic);
    expect(slow.state.flowPending, isTrue);
    await slow.stream.firstWhere((s) => !s.flowPending);
    expect(slow.state.flow, isNotNull);
  });

  test('a free visit skips the payment step', () {
    final f = BookingFlow(steps: ['need', 'time', 'review', 'payment']);
    final paid = BookingFlowState(
        mode: BookingMode.online, clinic: clinic, flow: f, slotPrice: 300000);
    expect(paid.stepAfter(BookingStep.review), BookingStep.payment);
    final free = BookingFlowState(
        mode: BookingMode.online, clinic: clinic, flow: f, slotPrice: 0);
    expect(free.stepAfter(BookingStep.review), isNull);
  });

  group('server steps without "clinic"', () {
    // As dev sent on 2026-12-21: chooseClinic true, no "clinic" step.
    final offline = BookingFlow(
        chooseClinic: true,
        steps: ['need', 'location', 'branch', 'doctor', 'time']);
    final online = BookingFlow(
        chooseClinic: true, steps: ['need', 'doctor', 'time']);
    final twoBranches = BookingClinic(
      id: 'cl-weight',
      supportsOffline: true,
      branches: [BookingBranch(id: 'br-q2'), BookingBranch(id: 'br-q7')],
    );

    test('offline with the clinic settled: HF2 is the branch pick', () {
      final s = BookingFlowState(
          mode: BookingMode.offline, clinic: twoBranches, flow: offline);
      expect(s.steps, offline.orderedSteps);
      expect(s.stepAfter(BookingStep.need), BookingStep.branch);
      // HF2 asks with "clinic": the step after the branch pick.
      expect(s.stepAfter(BookingStep.clinic), BookingStep.doctor);
    });

    test('online with the clinic settled: straight to the doctor', () {
      final s = BookingFlowState(
          mode: BookingMode.online, clinic: clinic, flow: online);
      expect(s.steps, online.orderedSteps);
      expect(s.stepAfter(BookingStep.need), BookingStep.doctor);
    });

    test('no clinic settled (several clinics): the user picks on HF2', () {
      final s = BookingFlowState(mode: BookingMode.online, flow: online);
      expect(s.stepAfter(BookingStep.need), BookingStep.clinic);
      expect(s.stepAfter(BookingStep.clinic), BookingStep.doctor);
      final o = BookingFlowState(mode: BookingMode.offline, flow: offline);
      expect(o.steps.take(3),
          [BookingStep.need, BookingStep.clinic, BookingStep.location]);
    });

    group('the cubit settles the clinic', () {
      late BookingFlowCubit noClinic;

      setUp(() {
        noClinic = BookingFlowCubit(BookingRepository(
          source: _NoClinicStepSource(),
          disk: MemoryBookingDiskCache(),
        ));
      });

      tearDown(() => noClinic.close());

      Future<BookingFlowState> pickNeed(BookingMode mode, String id) async {
        noClinic
          ..selectMode(mode)
          ..selectSpecialty(BookingSpecialty(id: id));
        return noClinic.stream
            .firstWhere((s) => !s.flowPending)
            .timeout(const Duration(seconds: 2));
      }

      test('online: the need\'s only clinic is picked, then the doctor',
          () async {
        final s = await pickNeed(BookingMode.online, 'sp-nutrition');
        expect(s.clinic?.id, 'cl-weight');
        expect(s.stepAfter(BookingStep.need), BookingStep.doctor);
      });

      test('offline: the only clinic is picked, its branches on HF2',
          () async {
        final s = await pickNeed(BookingMode.offline, 'sp-nutrition');
        expect(s.clinic?.id, 'cl-weight');
        expect(s.stepAfter(BookingStep.need), BookingStep.branch);
      });

      test('several clinics: none is picked, HF2 comes back', () async {
        final s = await pickNeed(BookingMode.online, 'sp-diabetes');
        expect(s.clinic, isNull);
        expect(s.stepAfter(BookingStep.need), BookingStep.clinic);
      });
    });
  });

  test('the server picks clinic and branch: both settled, HF2 skipped',
      () async {
    final c = BookingFlowCubit(BookingRepository(
      source: _ServerPicksSource(),
      disk: MemoryBookingDiskCache(),
    ));
    addTearDown(c.close);
    c
      ..selectMode(BookingMode.offline)
      ..selectSpecialty(BookingSpecialty(id: 'sp-diabetes'));
    final s = await c.stream
        .firstWhere((s) => s.branch != null)
        .timeout(const Duration(seconds: 2));
    expect(s.clinic?.id, 'cl-weight');
    expect(s.branch?.id, 'br-q7');
    expect(s.stepAfter(BookingStep.need), BookingStep.doctor);
  });

  test('3d: switching to offline keeps the need and the note only', () {
    cubit
      ..selectMode(BookingMode.online)
      ..selectSpecialty(specialty)
      ..selectClinic(clinic)
      ..setNote('đau đầu')
      ..switchModeKeepingNeed(BookingMode.offline);
    expect(cubit.state.mode, BookingMode.offline);
    expect(cubit.state.specialty?.id, specialty.id);
    expect(cubit.state.note, 'đau đầu');
    expect(cubit.state.clinic, isNull);
    expect(cubit.state.slot, isNull);
  });

  test('hasInput: only what leaving the flow would lose', () {
    cubit
      ..selectMode(BookingMode.offline)
      ..selectSpecialty(specialty);
    expect(cubit.state.hasInput, isFalse);
    cubit.setNote('x');
    expect(cubit.state.hasInput, isTrue);
  });

  group('submit (5d)', () {
    test('a second tap while sending does nothing', () async {
      pickUpToSlot();
      final first = cubit.submit();
      expect(cubit.state.submitting, isTrue);
      expect(await cubit.submit(), isNull);
      await first;
      expect(cubit.state.submitting, isFalse);
    });

    test('slot taken (5c): the time is cleared for a new pick', () async {
      final source = BookingMockSource(latency: Duration.zero);
      final r =
          BookingRepository(source: source, disk: MemoryBookingDiskCache());
      final c = BookingFlowCubit(r);
      addTearDown(c.close);
      c
        ..selectMode(BookingMode.offline)
        ..selectClinic(clinic)
        ..selectBranch(clinic.branches.first)
        ..selectSlot(slot, price: 500000);
      // Let the flow/doctor prefetches finish so the failure hits the POST.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      source.failNext(409, 'booking_slot_taken');
      final result = await c.submit();
      expect(result?.failureOrNull?.code, 'booking_slot_taken');
      expect(c.state.slot, isNull);
      expect(c.state.submitting, isFalse);
    });

    test('a resend after a failure carries the same key', () async {
      final source = _RecordingSource();
      final c = BookingFlowCubit(
          BookingRepository(source: source, disk: MemoryBookingDiskCache()));
      addTearDown(c.close);
      c
        ..selectMode(BookingMode.offline)
        ..selectClinic(clinic)
        ..selectBranch(clinic.branches.first)
        ..selectSlot(slot, price: 500000);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      source.failNext(500, 'booking_error');
      expect((await c.submit())?.failureOrNull?.isRetryable, isTrue);
      final key = c.state.idempotencyKey;
      expect(key, isNotNull);
      expect((await c.submit())?.dataOrNull, isNotNull);
      expect(source.keys.last, key);
      expect(c.state.idempotencyKey, isNull);
    });

    group('never books twice', () {
      late _RecordingSource source;
      late BookingFlowCubit c;

      setUp(() async {
        source = _RecordingSource();
        c = BookingFlowCubit(
            BookingRepository(source: source, disk: MemoryBookingDiskCache()));
        c
          ..selectMode(BookingMode.offline)
          ..selectClinic(clinic)
          ..selectBranch(clinic.branches.first)
          ..selectDoctor(doctor)
          ..selectSlot(slot, price: 520000);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      tearDown(() => c.close());

      test('once booked the same choice cannot be sent again', () async {
        c.setNote('Đau gối');
        expect((await c.submit())?.dataOrNull, isNotNull);
        expect(c.state.canSubmit, isFalse);
        expect(c.state.hasInput, isFalse, reason: 'nothing left to lose');
        expect(await c.submit(), isNull);
        expect(source.keys, hasLength(1));
      });

      test('picking a time after booking starts a new booking', () async {
        await c.submit();
        c.selectSlot(slot, price: 520000);
        expect(c.state.canSubmit, isTrue);
        await c.submit();
        expect(source.keys.toSet(), hasLength(2));
      });

      test('lost answer, then the same doctor and time picked again', () async {
        source.loseNextAnswer = true;
        expect((await c.submit())?.failureOrNull?.isRetryable, isTrue);
        c
          ..selectDoctor(doctor)
          ..selectSlot(slot, price: 520000);
        expect((await c.submit())?.dataOrNull, isNotNull);
        expect(source.keys.toSet(), hasLength(1));
        expect(source.bookedIds, hasLength(1));
      });

      test('lost answer, then the note edited', () async {
        source.loseNextAnswer = true;
        await c.submit();
        c.setNote('Đau gối');
        expect((await c.submit())?.dataOrNull, isNotNull);
        expect(source.bookedIds, hasLength(1));
      });

      test('"Sửa" does nothing while sending', () async {
        final sending = c.submit();
        c.restartFromPlace();
        expect(c.state.clinic, isNotNull);
        await sending;
      });
    });
  });

  test('loads the server flow and follows its steps', () async {
    cubit.selectMode(BookingMode.online);
    cubit.selectClinic(BookingClinic(id: 'cl-endo', allowChooseDoctor: false));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final steps = cubit.state.steps;
    expect(steps, isNot(contains(BookingStep.doctor)));
    expect(cubit.state.stepAfter(BookingStep.clinic), BookingStep.time);
    expect(steps.last, BookingStep.payment);
  });
}
