import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_data_source.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/repo/booking/booking_result.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

/// Mock backend that counts calls per endpoint.
class _CountingSource extends BookingMockSource {
  _CountingSource({DateTime Function()? now})
      : super(latency: Duration.zero, now: now);

  final Map<String, int> calls = {};

  void _hit(String name) => calls[name] = (calls[name] ?? 0) + 1;

  @override
  Future<dynamic> bootstrap() {
    _hit('bootstrap');
    return super.bootstrap();
  }

  @override
  Future<dynamic> clinics({String? specialtyId, String? mode}) {
    _hit('clinics');
    return super.clinics(specialtyId: specialtyId, mode: mode);
  }

  @override
  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  }) {
    _hit('slots');
    return super.slots(
      clinicId: clinicId,
      mode: mode,
      branchId: branchId,
      doctorId: doctorId,
      from: from,
      days: days,
      excludeAppointmentId: excludeAppointmentId,
    );
  }

  @override
  Future<dynamic> appointments({String? tab, String? cursor}) {
    _hit('appointments');
    return super.appointments(tab: tab, cursor: cursor);
  }
}

void main() {
  late DateTime now;
  late _CountingSource source;
  late MemoryBookingDiskCache disk;
  late BookingRepository repo;

  setUp(() {
    now = DateTime.utc(2026, 12, 15, 1); // 08:00 in clinic time
    source = _CountingSource(now: () => now);
    disk = MemoryBookingDiskCache();
    repo = BookingRepository(
      source: source,
      disk: disk,
      clock: BookingClock(deviceNow: () => now),
      now: () => now,
    );
  });

  group('cache and in-flight dedup', () {
    test('identical requests in flight are sent once', () async {
      final results = await Future.wait([
        repo.clinics(specialtyId: 'sp-diabetes', mode: BookingMode.offline),
        repo.clinics(specialtyId: 'sp-diabetes', mode: BookingMode.offline),
      ]);
      expect(source.calls['clinics'], 1);
      expect(results.every((r) => r is BookingSuccess), isTrue);
    });

    test('a prefetch serves the screen that opens next without a request',
        () async {
      repo.prefetchClinics(specialtyId: 'sp-diabetes', mode: BookingMode.online);
      final result = await repo.clinics(
          specialtyId: 'sp-diabetes', mode: BookingMode.online);
      expect(source.calls['clinics'], 1);
      expect(result.dataOrNull, isNotEmpty);
    });

    test('catalog stays cached 5 minutes, then refetches', () async {
      await repo.clinics(mode: BookingMode.online);
      now = now.add(const Duration(minutes: 4));
      final cached = await repo.clinics(mode: BookingMode.online);
      expect((cached as BookingSuccess).fromCache, isTrue);
      expect(source.calls['clinics'], 1);

      now = now.add(const Duration(minutes: 2));
      await repo.clinics(mode: BookingMode.online);
      expect(source.calls['clinics'], 2);
    });

    test('slots are reused for 30 s only', () async {
      const query = BookingSlotQuery(
          clinicId: 'cl-weight', mode: BookingMode.offline, branchId: 'br-q2');
      await repo.slots(query);
      now = now.add(const Duration(seconds: 20));
      await repo.slots(query);
      expect(source.calls['slots'], 1);
      now = now.add(const Duration(seconds: 15));
      await repo.slots(query);
      expect(source.calls['slots'], 2);
    });

    test('force bypasses the cache', () async {
      await repo.clinics(mode: BookingMode.online);
      await repo.clinics(mode: BookingMode.online, force: true);
      expect(source.calls['clinics'], 2);
    });

    test('peekClinic finds a clinic inside a loaded list', () async {
      await repo.clinics(mode: BookingMode.offline);
      final clinic = repo.peekClinic('cl-weight');
      expect(clinic?.branches, hasLength(4));
    });
  });

  group('bootstrap on disk', () {
    test('warmUp paints from disk, then refreshes in the background',
        () async {
      await repo.bootstrap();
      expect(disk.entries.containsKey('bootstrap'), isTrue);

      final restarted = BookingRepository(
        source: source,
        disk: disk,
        clock: BookingClock(deviceNow: () => now),
        now: () => now,
      );
      await restarted.warmUp();
      expect(restarted.cachedBootstrap?.specialties, isNotEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(source.calls['bootstrap'], 2);
    });

    test('clearUserData wipes memory and disk', () async {
      await repo.bootstrap();
      await repo.appointments();
      await repo.clearUserData();
      expect(repo.cachedBootstrap, isNull);
      expect(repo.peekAppointments(), isNull);
      expect(disk.entries, isEmpty);
    });
  });

  group('writes patch the caches', () {
    CreateBookingAppointmentRequest offlineRequest(String startAt) =>
        CreateBookingAppointmentRequest(
          clinicId: 'cl-weight',
          mode: 'offline',
          branchId: 'br-q2',
          doctorId: 'dr-ha',
          startAt: startAt,
          expectedPrice: 500000,
        );

    test('create adds to the cached upcoming list without refetching',
        () async {
      await repo.appointments();
      final created = await repo.createAppointment(
        offlineRequest('2026-12-16T08:00:00+07:00'),
        idempotencyKey: 'k1',
      );
      expect(created, isA<BookingSuccess<BookingAppointment>>());
      expect(source.calls['appointments'], 1);
      final items = repo.peekAppointments()!.items;
      expect(items.map((a) => a.id), [created.dataOrNull!.id]);
      expect(items.single.status, BookingAppointmentStatus.confirmed);
    });

    test('the same Idempotency-Key never books twice', () async {
      final a = await repo.createAppointment(
          offlineRequest('2026-12-16T08:00:00+07:00'),
          idempotencyKey: 'same');
      final b = await repo.createAppointment(
          offlineRequest('2026-12-16T08:00:00+07:00'),
          idempotencyKey: 'same');
      expect(a.dataOrNull!.id, b.dataOrNull!.id);
    });

    test('cancel moves the appointment out of upcoming', () async {
      final created = await repo.createAppointment(
          offlineRequest('2026-12-16T08:00:00+07:00'),
          idempotencyKey: 'k2');
      await repo.appointments(force: true);
      expect(repo.peekAppointments()!.items, hasLength(1));

      final id = created.dataOrNull!.id;
      final cancelled = await repo.cancel(id, CancelBookingRequest());
      expect(cancelled.dataOrNull!.status, BookingAppointmentStatus.cancelled);
      expect(repo.peekAppointments()!.items, isEmpty);
      expect(repo.peekAppointment(id)?.status,
          BookingAppointmentStatus.cancelled);
    });

    test('a booking marks slots stale but keeps them for instant paint',
        () async {
      const query = BookingSlotQuery(
          clinicId: 'cl-weight', mode: BookingMode.offline, branchId: 'br-q2');
      await repo.slots(query);
      await repo.createAppointment(
          offlineRequest('2026-12-16T08:00:00+07:00'),
          idempotencyKey: 'k3');
      expect(repo.peekSlots(query), isNotNull);
      await repo.slots(query);
      expect(source.calls['slots'], 2);
    });
  });

  group('failures keep error.code', () {
    test('409 slot taken', () async {
      source.failNext(409, BookingFailure.slotTaken);
      final result = await repo.createAppointment(
        CreateBookingAppointmentRequest(
            clinicId: 'cl-weight', mode: 'online', startAt: 'x'),
        idempotencyKey: 'k',
      );
      final failure = result.failureOrNull!;
      expect(failure.code, BookingFailure.slotTaken);
      expect(failure.statusCode, 409);
      expect(failure.kind, BookingFailureKind.business);
    });

    test('price changed carries the new price', () async {
      source.failNext(409, BookingFailure.priceChanged,
          data: {'newPrice': 550000});
      final result = await repo.createAppointment(
        CreateBookingAppointmentRequest(
            clinicId: 'cl-weight', mode: 'online', startAt: 'x'),
        idempotencyKey: 'k',
      );
      expect(result.failureOrNull!.newPrice, 550000);
    });

    test('a failed read is not cached', () async {
      source.failNext(503, BookingFailure.timesheetUnavailable);
      final first = await repo.clinics(mode: BookingMode.online);
      expect(first.failureOrNull!.isRetryable, isTrue);
      final second = await repo.clinics(mode: BookingMode.online);
      expect(second, isA<BookingSuccess>());
    });
  });

  group('BookingFailure.from', () {
    RequestOptions options() => RequestOptions(path: '/x');

    test('connection error is offline', () {
      final f = BookingFailure.from(DioException(
          requestOptions: options(), type: DioExceptionType.connectionError));
      expect(f.isOffline, isTrue);
    });

    test('5xx without a code is a server failure', () {
      final f = BookingFailure.from(DioException(
        requestOptions: options(),
        type: DioExceptionType.badResponse,
        response: Response(
            requestOptions: options(), statusCode: 502, data: '<html>'),
      ));
      expect(f.kind, BookingFailureKind.server);
    });

    test('booking_error (500 with a code) can be retried, a 4xx cannot', () {
      BookingFailure fail(int status, String code) => BookingFailure.fromBody({
            'meta': {'success': false},
            'error': {'code': code, 'message': 'Lỗi'},
          }, status);
      expect(fail(500, 'booking_error').isRetryable, isTrue);
      expect(fail(400, 'booking_invalid').isRetryable, isFalse);
    });

    test('a connection dropped before the answer can be retried', () {
      final f = BookingFailure.from(DioException(
        requestOptions: options(),
        error: const HttpException('Connection closed before full header'),
      ));
      expect(f.kind, BookingFailureKind.network);
      expect(f.isRetryable, isTrue);
      expect(f.isOutcomeUnknown, isTrue);
    });

    test('a 200 with meta.success false is a business failure', () {
      final f = BookingFailure.fromBody({
        'meta': {'success': false},
        'error': {'code': 'booking_invalid', 'message': 'Sai luồng'},
      }, 200);
      expect(f.code, BookingFailure.invalid);
      expect(f.serverMessage, 'Sai luồng');
    });
  });

  group('server clock', () {
    test('syncs from serverTime and corrects a wrong device clock', () async {
      // Device runs 3 minutes late.
      final deviceNow = DateTime.utc(2026, 12, 15, 1, 0);
      final clock = BookingClock(deviceNow: () => deviceNow);
      clock.sync('2026-12-15T08:03:00+07:00');
      expect(clock.now(), DateTime.utc(2026, 12, 15, 1, 3));
      expect(clock.remainingUntil('2026-12-15T08:13:00+07:00'),
          const Duration(minutes: 10));
      expect(clock.remainingUntil('2026-12-15T08:00:00+07:00'), Duration.zero);
    });

    test('wall time ignores the device time zone', () {
      final wall = BookingTime.wall('2026-12-15T08:40:00+07:00')!;
      expect([wall.hour, wall.minute], [8, 40]);
      expect(BookingTime.instant('2026-12-15T08:40:00+07:00'),
          DateTime.utc(2026, 12, 15, 1, 40));
      final other = BookingTime.wall('2026-12-15T08:40:00-09:00')!;
      expect([other.hour, other.minute], [8, 40]);
      expect(BookingTime.wall('2026-12-15')!.day, 15);
    });
  });

  test('mock is off by default', () {
    expect(kBookingMockEnabled, isFalse);
  });
}
