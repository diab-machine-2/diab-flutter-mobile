import 'dart:async';
import 'dart:convert';

import 'package:medical/src/model/request/booking/booking_requests.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/booking/booking_benefit.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/model/response/booking/booking_payment.dart';

import 'booking_data_source.dart';
import 'booking_disk_cache.dart';
import 'booking_mock_source.dart';
import 'booking_result.dart';
import 'booking_time.dart';

/// Parameters of `GET slots`, also the cache key.
class BookingSlotQuery {
  const BookingSlotQuery({
    required this.clinicId,
    required this.mode,
    this.branchId,
    this.doctorId,
    this.from,
    this.days = 30,
    this.excludeAppointmentId,
  });

  final String clinicId;
  final BookingMode mode;
  final String? branchId;

  /// null = "Để DiaB chọn".
  final String? doctorId;

  /// `yyyy-MM-dd`; null = today (server side).
  final String? from;
  final int days;

  /// The appointment being rescheduled, so its own slot shows as free.
  final String? excludeAppointmentId;

  String get cacheKey => 'slots|$clinicId|${mode.apiValue}|$branchId|'
      '$doctorId|$from|$days|$excludeAppointmentId';
}

/// Data access of the new booking flow (`App/BookingApp/...`), built so
/// screens rarely wait (plan "Quy tắc để UI mượt"):
/// - memory cache per request, with a TTL per kind of data;
/// - identical requests in flight are sent once ([_load]);
/// - `prefetchX` warms the next step while the screen transition runs;
/// - `peekX` returns the last copy at any age, to paint before refreshing;
/// - bootstrap and the first page of upcoming appointments survive restarts
///   on disk ([warmUp]);
/// - writes (create, reschedule, cancel) patch the caches from their
///   response instead of refetching lists.
///
/// One shared [instance] so the cache outlives screens; tests build their
/// own with a fake [BookingDataSource].
class BookingRepository {
  BookingRepository({
    BookingDataSource? source,
    BookingDiskCache? disk,
    BookingClock? clock,
    DateTime Function()? now,
  })  : _source = source ??
            (kBookingMockEnabled ? BookingMockSource() : BookingApiSource()),
        _disk = disk ?? SharedPrefsBookingDiskCache(),
        clock = clock ?? BookingClock(),
        _now = now ?? DateTime.now;

  static final BookingRepository instance = BookingRepository();

  /// Specialties, clinics, doctors, flow: change rarely.
  static const catalogTtl = Duration(minutes: 5);

  /// Long enough for a prefetch fired on tap to serve the screen that opens
  /// right after; short enough that HF3 never books from stale availability.
  static const slotsTtl = Duration(seconds: 30);
  static const appointmentsTtl = Duration(seconds: 30);

  static const _diskBootstrap = 'bootstrap';
  static const _diskUpcoming = 'appointments_upcoming';
  static const _upcoming = 'upcoming';
  static const _past = 'past';

  final BookingDataSource _source;
  final BookingDiskCache _disk;
  final DateTime Function() _now;

  /// Server-corrected clock for countdowns and deadlines.
  final BookingClock clock;

  final Map<String, _Entry> _memory = {};
  final Map<String, Future<BookingResult<Object?>>> _inFlight = {};

  // ---------------------------------------------------------------- startup

  /// Loads the disk copies into memory (as stale, so the next read still
  /// refreshes), then refreshes bootstrap in the background. Call once the
  /// user is logged in and the new flow is enabled; safe to call again.
  Future<void> warmUp() async {
    await Future.wait([
      _restore(_diskBootstrap, 'bootstrap', BookingBootstrap.fromJson),
      _restore(_diskUpcoming, _appointmentsKey(_upcoming),
          BookingAppointmentPage.fromJson),
    ]);
    unawaited(bootstrap());
  }

  Future<void> _restore<T>(String diskKey, String memoryKey,
      T Function(Map<String, dynamic>) parse) async {
    if (_memory.containsKey(memoryKey)) return;
    try {
      final raw = await _disk.read(diskKey);
      if (raw == null) return;
      final value = parse(jsonDecode(raw) as Map<String, dynamic>);
      _memory[memoryKey] = _Entry(value, _Entry.outdated);
    } catch (_) {
      // A corrupt or outdated copy only costs the instant first paint.
    }
  }

  /// Logout: appointments belong to the account.
  Future<void> clearUserData() async {
    _memory.clear();
    _inFlight.clear();
    await _disk.clear();
  }

  // ---------------------------------------------------------------- catalog

  BookingBootstrap? get cachedBootstrap => _peek<BookingBootstrap>('bootstrap');

  Future<BookingResult<BookingBootstrap>> bootstrap({bool force = false}) =>
      _load(
        key: 'bootstrap',
        ttl: catalogTtl,
        force: force,
        diskKey: _diskBootstrap,
        fetch: _source.bootstrap,
        parse: (data) => BookingBootstrap.fromJson(_map(data)),
      );

  String _specialtiesKey(BookingMode? mode) => 'specialties|${mode?.apiValue}';

  /// HF1 paints from this (or [cachedBootstrap]) before refreshing.
  List<BookingSpecialty>? peekSpecialties({BookingMode? mode}) =>
      _peek<List<BookingSpecialty>>(_specialtiesKey(mode));

  Future<BookingResult<List<BookingSpecialty>>> specialties(
          {BookingMode? mode, bool force = false}) =>
      _load(
        key: _specialtiesKey(mode),
        ttl: catalogTtl,
        force: force,
        fetch: () => _source.specialties(mode: mode?.apiValue),
        parse: (data) => _list(data, BookingSpecialty.fromJson),
      );

  String _clinicsKey(String? specialtyId, BookingMode? mode) =>
      'clinics|$specialtyId|${mode?.apiValue}';

  List<BookingClinic>? peekClinics({String? specialtyId, BookingMode? mode}) =>
      _peek<List<BookingClinic>>(_clinicsKey(specialtyId, mode));

  Future<BookingResult<List<BookingClinic>>> clinics({
    String? specialtyId,
    BookingMode? mode,
    bool force = false,
  }) =>
      _load(
        key: _clinicsKey(specialtyId, mode),
        ttl: catalogTtl,
        force: force,
        fetch: () =>
            _source.clinics(specialtyId: specialtyId, mode: mode?.apiValue),
        parse: (data) => _list(data, BookingClinic.fromJson),
      );

  void prefetchClinics({String? specialtyId, BookingMode? mode}) =>
      unawaited(clinics(specialtyId: specialtyId, mode: mode));

  /// A clinic from any list already loaded (deep link, HF2b): no request.
  BookingClinic? peekClinic(String id) {
    final single = _peek<BookingClinic>('clinic|$id');
    if (single != null) return single;
    for (final entry in _memory.entries) {
      final value = entry.value.value;
      if (entry.key.startsWith('clinics|') && value is List<BookingClinic>) {
        for (final c in value) {
          if (c.id == id) return c;
        }
      }
    }
    return null;
  }

  Future<BookingResult<BookingClinic>> clinic(String id, {bool force = false}) =>
      _load(
        key: 'clinic|$id',
        ttl: catalogTtl,
        force: force,
        fetch: () => _source.clinic(id),
        parse: (data) => BookingClinic.fromJson(_map(data)),
      );

  String _doctorsKey(String? clinicId, BookingMode? mode, String? branchId) =>
      'doctors|$clinicId|${mode?.apiValue}|$branchId';

  List<BookingDoctor>? peekDoctors({
    String? clinicId,
    BookingMode? mode,
    String? branchId,
  }) =>
      _peek<List<BookingDoctor>>(_doctorsKey(clinicId, mode, branchId));

  Future<BookingResult<List<BookingDoctor>>> doctors({
    String? clinicId,
    BookingMode? mode,
    String? branchId,
    bool force = false,
  }) =>
      _load(
        key: _doctorsKey(clinicId, mode, branchId),
        ttl: catalogTtl,
        force: force,
        fetch: () => _source.doctors(
          clinicId: clinicId,
          mode: mode?.apiValue,
          branchId: branchId,
        ),
        parse: (data) => _list(data, BookingDoctor.fromJson),
      );

  void prefetchDoctors({
    String? clinicId,
    BookingMode? mode,
    String? branchId,
  }) =>
      unawaited(doctors(clinicId: clinicId, mode: mode, branchId: branchId));

  /// A doctor from any list already loaded: BS2b paints from it at once.
  BookingDoctor? peekDoctor(String id) {
    final single = _peek<BookingDoctor>('doctor|$id');
    if (single != null) return single;
    for (final entry in _memory.entries) {
      final value = entry.value.value;
      if (entry.key.startsWith('doctors|') && value is List<BookingDoctor>) {
        for (final d in value) {
          if (d.id == id) return d;
        }
      }
    }
    return null;
  }

  Future<BookingResult<BookingDoctor>> doctor(String id, {bool force = false}) =>
      _load(
        key: 'doctor|$id',
        ttl: catalogTtl,
        force: force,
        fetch: () => _source.doctor(id),
        parse: (data) => BookingDoctor.fromJson(_map(data)),
      );

  BookingSlotResult? peekSlots(BookingSlotQuery query) =>
      _peek<BookingSlotResult>(query.cacheKey);

  Future<BookingResult<BookingSlotResult>> slots(BookingSlotQuery query,
          {bool force = false}) =>
      _load(
        key: query.cacheKey,
        ttl: slotsTtl,
        force: force,
        fetch: () => _source.slots(
          clinicId: query.clinicId,
          mode: query.mode.apiValue,
          branchId: query.branchId,
          doctorId: query.doctorId,
          from: query.from,
          days: query.days,
          excludeAppointmentId: query.excludeAppointmentId,
        ),
        parse: (data) => BookingSlotResult.fromJson(_map(data)),
      );

  void prefetchSlots(BookingSlotQuery query) => unawaited(slots(query));

  String _flowKey(BookingMode? mode, String? specialtyId, String? clinicId) =>
      'flow|${mode?.apiValue}|$specialtyId|$clinicId';

  BookingFlow? peekFlow(
          {BookingMode? mode, String? specialtyId, String? clinicId}) =>
      _peek<BookingFlow>(_flowKey(mode, specialtyId, clinicId));

  Future<BookingResult<BookingFlow>> flow({
    BookingMode? mode,
    String? specialtyId,
    String? clinicId,
    bool force = false,
  }) =>
      _load(
        key: _flowKey(mode, specialtyId, clinicId),
        ttl: catalogTtl,
        force: force,
        fetch: () => _source.flow(
            mode: mode?.apiValue, specialtyId: specialtyId, clinicId: clinicId),
        parse: (data) => BookingFlow.fromJson(_map(data)),
      );

  void prefetchFlow({BookingMode? mode, String? specialtyId, String? clinicId}) =>
      unawaited(flow(mode: mode, specialtyId: specialtyId, clinicId: clinicId));

  // ----------------------------------------------------------- appointments

  String _appointmentsKey(String tab) => 'appointments|$tab';

  /// First page of a tab (`upcoming` | `past`) at any age, for instant paint.
  BookingAppointmentPage? peekAppointments({String tab = _upcoming}) =>
      _peek<BookingAppointmentPage>(_appointmentsKey(tab));

  /// One page of "Lịch của tôi". Only the first page of each tab is cached
  /// (and the upcoming one kept on disk); later pages always hit the server.
  Future<BookingResult<BookingAppointmentPage>> appointments({
    String tab = _upcoming,
    String? cursor,
    bool force = false,
  }) {
    Future<dynamic> fetch() => _source.appointments(tab: tab, cursor: cursor);
    BookingAppointmentPage parse(dynamic data) =>
        BookingAppointmentPage.fromJson(_map(data));
    if (cursor != null) {
      return _load(
        key: 'appointments-page|$tab|$cursor',
        ttl: Duration.zero,
        force: true,
        fetch: fetch,
        parse: parse,
        remember: false,
      );
    }
    return _load(
      key: _appointmentsKey(tab),
      ttl: appointmentsTtl,
      force: force,
      diskKey: tab == _upcoming ? _diskUpcoming : null,
      fetch: fetch,
      parse: parse,
    );
  }

  /// Kind of the visit booked last, whatever became of it: "Đặt lịch mới" on
  /// the list opens the same flow (PO, 23/12). Offline when nothing was ever
  /// booked. Looks at the first page of both tabs, and only at what is already
  /// known when the server takes longer than [wait].
  Future<BookingMode> lastBookedMode(
      {Duration wait = const Duration(seconds: 1)}) async {
    await Future.wait([
      for (final tab in const [_upcoming, _past]) appointments(tab: tab),
    ]).then<void>((_) {}).timeout(wait, onTimeout: () {});
    return _lastKnownMode();
  }

  /// [lastBookedMode] without a request; null until both tabs are known, and
  /// again once a change made here (a cancel) outdated one of them.
  BookingMode? peekLastBookedMode() {
    for (final tab in const [_upcoming, _past]) {
      final entry = _memory[_appointmentsKey(tab)];
      if (entry == null || entry.isOutdated) return null;
    }
    return _lastKnownMode();
  }

  BookingMode _lastKnownMode() {
    BookingMode? mode;
    DateTime? latest;
    for (final tab in const [_upcoming, _past]) {
      for (final a in peekAppointments(tab: tab)?.items ??
          const <BookingAppointment>[]) {
        final booked = BookingTime.instant(a.createdAt);
        if (a.mode == null || booked == null) continue;
        if (latest != null && !booked.isAfter(latest)) continue;
        latest = booked;
        mode = a.mode;
      }
    }
    return mode ?? BookingMode.offline;
  }

  /// An appointment from the detail cache or any cached list (HF9 opens
  /// from a list item, push or deep link without a spinner).
  BookingAppointment? peekAppointment(String id) {
    final single = _peek<BookingAppointment>('appointment|$id');
    if (single != null) return single;
    for (final tab in const [_upcoming, _past]) {
      for (final a in peekAppointments(tab: tab)?.items ?? const []) {
        if (a.id == id) return a;
      }
    }
    return null;
  }

  Future<BookingResult<BookingAppointment>> appointment(String id,
      {bool force = true}) async {
    final result = await _load(
      key: 'appointment|$id',
      ttl: appointmentsTtl,
      force: force,
      fetch: () => _source.appointment(id),
      parse: (data) => BookingAppointment.fromJson(_map(data)),
    );
    if (result case BookingSuccess(:final data)) _putAppointment(data);
    return result;
  }

  /// Whether the bundle pays for this visit. Never cached: the uses left
  /// change with every booking, also on another device.
  Future<BookingResult<BookingBenefitQuote>> benefit({
    required String clinicId,
    required BookingMode mode,
    String? specialtyId,
    String? doctorId,
  }) =>
      _call(
        () => _source.benefit(
          clinicId: clinicId,
          mode: mode.apiValue,
          specialtyId: specialtyId,
          doctorId: doctorId,
        ),
        (data) => BookingBenefitQuote.fromJson(_map(data)),
      );

  /// `POST appointments`. [idempotencyKey] comes from the flow (made once
  /// per "Đặt lịch" tap, reused on every resend), so a retry after a lost
  /// response never books twice.
  Future<BookingResult<BookingAppointment>> createAppointment(
    CreateBookingAppointmentRequest request, {
    required String idempotencyKey,
  }) =>
      _write(() => _source.createAppointment(idempotencyKey, request),
          availabilityChanged: true);

  Future<BookingResult<BookingAppointment>> reschedule(
          String id, RescheduleBookingRequest request) =>
      _write(() => _source.reschedule(id, request),
          availabilityChanged: true, appointmentId: id);

  Future<BookingResult<BookingAppointment>> cancel(
          String id, CancelBookingRequest request) =>
      _write(() => _source.cancel(id, request),
          availabilityChanged: true, appointmentId: id);

  /// A fresh VNPAY link for an appointment waiting for payment. Never
  /// cached: VNPAY refuses a link whose attempt was cancelled, so every
  /// try needs a new one.
  Future<BookingResult<BookingPaymentLink>> paymentLink(String id) =>
      _call(() => _source.paymentUrl(id),
          (data) => BookingPaymentLink.fromJson(_map(data)));

  /// What the server knows about the last payment of [id].
  Future<BookingResult<BookingPaymentState>> paymentState(String id) =>
      _call(() => _source.paymentState(id),
          (data) => BookingPaymentState.fromJson(_map(data)));

  /// Uploads one HF4 photo (a JPEG file) and returns its URL.
  /// [onProgress] goes from 0 to 1.
  Future<BookingResult<String>> uploadPhoto(String path,
          {void Function(double progress)? onProgress}) =>
      _call(
        () => _source.uploadImage(path, onProgress: (sent, total) {
          if (total > 0) onProgress?.call((sent / total).clamp(0.0, 1.0));
        }),
        (data) =>
            _imageUrl(data) ??
            (throw const BookingFailure(kind: BookingFailureKind.unexpected)),
      );

  // TODO(BE): confirm the answer of App/Image/Upload; the API doc only says
  // it returns the URLs for `photoUrls`.
  static String? _imageUrl(dynamic data) {
    if (data is String) return data.trim().isEmpty ? null : data.trim();
    if (data is List) return data.isEmpty ? null : _imageUrl(data.first);
    if (data is Map) {
      for (final key in const [
        'url',
        'imageUrl',
        'fileUrl',
        'urls',
        'imageUrls',
        'images',
        'items',
      ]) {
        final url = _imageUrl(data[key]);
        if (url != null) return url;
      }
    }
    return null;
  }

  /// One request, no cache.
  Future<BookingResult<T>> _call<T>(Future<dynamic> Function() send,
      T Function(dynamic data) parse) async {
    try {
      final data = _unwrap(await send());
      _syncClock(data);
      return BookingSuccess(parse(data));
    } catch (e) {
      return BookingError(BookingFailure.from(e));
    }
  }

  Future<BookingResult<BookingAppointment>> _write(
    Future<dynamic> Function() call, {
    required bool availabilityChanged,
    String? appointmentId,
  }) async {
    try {
      final data = _unwrap(await call());
      _syncClock(data);
      final appointment = BookingAppointment.fromJson(_map(data));
      _putAppointment(appointment);
      if (availabilityChanged) {
        // Free slots and "Sớm nhất" moved: refetch on next read, but keep
        // the copies for instant paint.
        _markStale('slots|');
        _markStale('doctors|');
        _markStale('clinics|');
      }
      return BookingSuccess(appointment);
    } catch (e) {
      final failure = BookingFailure.from(e);
      if (appointmentId != null && failure.code == BookingFailure.conflict) {
        _markStale('appointment|$appointmentId');
      }
      if (failure.code == BookingFailure.slotTaken) {
        // 5c: HF3 must not offer the taken time again, not even at first.
        _memory.removeWhere((key, _) => key.startsWith('slots|'));
      }
      return BookingError(failure);
    }
  }

  final _changes = StreamController<BookingAppointment>.broadcast();

  /// Every fresh copy of an appointment (fetched, booked, changed or
  /// cancelled), so open lists follow without another request.
  Stream<BookingAppointment> get appointmentChanges => _changes.stream;

  /// Whether [a]'s time is over. The server lists it under "Đã qua" from then
  /// on, even while its status still says confirmed.
  bool isOver(BookingAppointment a) {
    final end = BookingTime.instant(a.endAt) ?? BookingTime.instant(a.startAt);
    return end != null && clock.now().isAfter(end);
  }

  /// Puts [a] in the detail cache and in the cached first pages: replaces
  /// it where it is, moves it between tabs when its status changed tab. Only
  /// the server moves one whose time is over ([isOver]).
  void _putAppointment(BookingAppointment a) {
    _changes.add(a);
    final now = _now();
    _memory['appointment|${a.id}'] = _Entry(a, now);

    final upKey = _appointmentsKey(_upcoming);
    final up = _memory[upKey];
    if (up != null && up.value is BookingAppointmentPage) {
      final page = up.value as BookingAppointmentPage;
      final items = page.items.where((x) => x.id != a.id).toList();
      final listed = items.length < page.items.length;
      if (a.status.isUpcoming && (listed || !isOver(a))) {
        items.add(a);
        items.sort((x, y) => (BookingTime.instant(x.startAt) ?? now)
            .compareTo(BookingTime.instant(y.startAt) ?? now));
      }
      _memory[upKey] = _Entry(page.copyWith(items: items), up.fetchedAt);
    }

    final pastKey = _appointmentsKey(_past);
    final past = _memory[pastKey];
    if (past != null && past.value is BookingAppointmentPage) {
      final page = past.value as BookingAppointmentPage;
      final index = page.items.indexWhere((x) => x.id == a.id);
      if (index >= 0) {
        final items = [...page.items]..[index] = a;
        _memory[pastKey] = _Entry(page.copyWith(items: items), past.fetchedAt);
      } else if (!a.status.isUpcoming) {
        // Its place in the past list depends on server ordering.
        _markStale(pastKey);
      }
    }
  }

  // --------------------------------------------------------------- internals

  T? _peek<T>(String key) {
    final value = _memory[key]?.value;
    return value is T ? value : null;
  }

  void _markStale(String prefix) {
    for (final key in _memory.keys.toList()) {
      if (key.startsWith(prefix)) {
        _memory[key] = _Entry(_memory[key]!.value, _Entry.outdated);
      }
    }
  }

  /// Memory hit inside [ttl], else joins the identical request in flight,
  /// else sends one. Never throws.
  Future<BookingResult<T>> _load<T>({
    required String key,
    required Duration ttl,
    required Future<dynamic> Function() fetch,
    required T Function(dynamic data) parse,
    bool force = false,
    String? diskKey,
    bool remember = true,
  }) {
    if (!force) {
      final hit = _memory[key];
      if (hit != null &&
          hit.value is T &&
          _now().difference(hit.fetchedAt) < ttl) {
        return Future.value(BookingSuccess<T>(hit.value as T, fromCache: true));
      }
    }
    final running = _inFlight[key];
    if (running != null) return running.then((r) => r as BookingResult<T>);

    final future = _fetch<T>(
      key: key,
      fetch: fetch,
      parse: parse,
      diskKey: diskKey,
      remember: remember,
    );
    _inFlight[key] = future;
    future.whenComplete(() {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    });
    return future;
  }

  Future<BookingResult<T>> _fetch<T>({
    required String key,
    required Future<dynamic> Function() fetch,
    required T Function(dynamic data) parse,
    required String? diskKey,
    required bool remember,
  }) async {
    try {
      final data = _unwrap(await fetch());
      _syncClock(data);
      final value = parse(data);
      if (remember) _memory[key] = _Entry(value, _now());
      if (diskKey != null) {
        unawaited(_disk.write(diskKey, jsonEncode(data)).catchError((_) {}));
      }
      return BookingSuccess<T>(value);
    } catch (e) {
      return BookingError<T>(BookingFailure.from(e));
    }
  }

  /// The envelope's `data`; a 200 with `meta.success == false` is a failure.
  dynamic _unwrap(dynamic raw) {
    final body = raw is String ? jsonDecode(raw) : raw;
    if (body is Map) {
      final meta = body['meta'];
      if (meta is Map && meta['success'] == false) {
        throw BookingFailure.fromBody(body, 200);
      }
      if (body.containsKey('data')) return body['data'];
    }
    return body;
  }

  void _syncClock(dynamic data) {
    if (data is Map && data['serverTime'] is String) {
      clock.sync(data['serverTime'] as String);
    }
  }

  static Map<String, dynamic> _map(dynamic data) =>
      Map<String, dynamic>.from(data as Map);

  static List<T> _list<T>(
          dynamic data, T Function(Map<String, dynamic>) parse) =>
      (data as List).map((e) => parse(_map(e))).toList();
}

class _Entry {
  _Entry(this.value, this.fetchedAt);

  /// [fetchedAt] of a copy that is only good for a first paint.
  static final outdated = DateTime.fromMillisecondsSinceEpoch(0);

  final Object? value;
  final DateTime fetchedAt;

  bool get isOutdated => fetchedAt == outdated;
}
