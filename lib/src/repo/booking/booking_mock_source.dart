import 'package:dio/dio.dart';
import 'package:medical/src/model/request/booking/booking_requests.dart';

import 'booking_data_source.dart';

/// Canned backend for building the booking UI before `App/BookingApp` is
/// deployed where the app can reach it. Shapes follow the BE doc examples
/// ("API đặt khám cho app", 14/12/2026). Slots are generated around today
/// in clinic time (+07:00); appointments live in memory for the session.
///
/// Turn on with `--dart-define=BOOKING_MOCK=true` (see
/// [kBookingMockEnabled]). Use [failNext] to try an error screen.
class BookingMockSource implements BookingDataSource {
  BookingMockSource({
    this.latency = const Duration(milliseconds: 350),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration latency;
  final DateTime Function() _now;

  final Map<String, Map<String, dynamic>> _appointments = {};
  final Map<String, String> _byIdempotencyKey = {};
  int _sequence = 0;
  ({int status, String code, Map<String, dynamic>? data})? _nextFailure;

  /// Makes the next call fail with this HTTP [status] and `error.code`,
  /// e.g. `failNext(409, 'booking_slot_taken')`.
  void failNext(int status, String code, {Map<String, dynamic>? data}) =>
      _nextFailure = (status: status, code: code, data: data);

  // -------------------------------------------------------------- catalog

  static const _specialtyDiabetes = 'sp-diabetes';
  static const _specialtyNutrition = 'sp-nutrition';
  static const _specialtyUnsure = 'sp-unsure';
  static const _clinicWeight = 'cl-weight';
  static const _clinicEndo = 'cl-endo';
  static const _branchQ2 = 'br-q2';
  static const _branchQ7 = 'br-q7';
  static const _branchQ1 = 'br-q1';
  static const _branchAnPhu = 'br-anphu';
  static const _clinicSolo = 'cl-solo';
  static const _doctorHa = 'dr-ha';
  static const _doctorMinh = 'dr-minh';

  static const _config = {
    'maxNoteLength': 250,
    'maxImages': 5,
    'maxImageSizeMb': 10,
    'reasonRequired': false,
    'holdMinutes': 10,
    'cancelBeforeHours': 2,
    'refundPolicyText':
        'Huỷ trước giờ khám 2 tiếng được hoàn 100% phí đã thanh toán.',
    'supportHotline': '8888',
    'zaloOaUrl': null,
    'cancelReasons': [
      {'code': 'change_plan', 'label': 'Thay đổi kế hoạch cá nhân'},
      {'code': 'wrong_booking', 'label': 'Đặt nhầm giờ hoặc bác sĩ'},
      {'code': 'feeling_better', 'label': 'Sức khoẻ đã tốt hơn'},
      {'code': 'other_place', 'label': 'Chọn khám nơi khác'},
      {'code': 'other', 'label': 'Lý do khác'},
    ],
  };

  List<Map<String, dynamic>> get _specialties => [
        {
          'id': _specialtyDiabetes,
          'name': 'Đái tháo đường',
          'description': 'Khám và điều chỉnh phác đồ đường huyết',
          'iconUrl': null,
          'kind': 'normal',
          'symptomSuggestions': [
            'Đường huyết cao',
            'Hạ đường huyết',
            'Tái khám định kỳ',
          ],
          'clinicCount': 2,
          'doctorCount': 2,
        },
        {
          'id': _specialtyNutrition,
          'name': 'Dinh dưỡng',
          'description': 'Tư vấn chế độ ăn, cân nặng',
          'iconUrl': null,
          'kind': 'normal',
          'symptomSuggestions': ['Tăng cân', 'Thực đơn tiểu đường'],
          'clinicCount': 1,
          'doctorCount': 1,
        },
        for (final (id, name) in const [
          ('sp-exercise', 'Vận động'),
          ('sp-obesity', 'Thừa cân, béo phì'),
          ('sp-mental', 'Tinh thần'),
          ('sp-prediabetes', 'Tiền đái tháo đường'),
          ('sp-gestational', 'Đái tháo đường thai kỳ'),
          ('sp-hypertension', 'Tăng huyết áp'),
        ])
          {
            'id': id,
            'name': name,
            'description': null,
            'iconUrl': null,
            'kind': 'normal',
            'symptomSuggestions': <String>[],
            'clinicCount': 1,
            'doctorCount': 1,
          },
        {
          'id': _specialtyUnsure,
          'name': 'Khám tổng quát / Cần tư vấn',
          'description': 'DiaB sẽ tư vấn chuyên khoa phù hợp',
          'iconUrl': null,
          'kind': 'general',
          'symptomSuggestions': <String>[],
          'clinicCount': 1,
          'doctorCount': 0,
        },
      ];

  Map<String, dynamic> _branch(String id) => switch (id) {
        _branchQ2 => {
            'id': _branchQ2,
            'name': 'Quận 2 – DiaB Bình Trưng',
            'address': '114 Đường số 51, Bình Trưng Tây, TP. Thủ Đức',
            'latitude': 10.7869,
            'longitude': 106.7581,
            'phone': null,
            'openingHours': 'T2–T7 07:00–17:00',
            'status': 'open',
            'nextAvailableAt': _at(1, 8, 0),
          },
        _branchQ1 => {
            'id': _branchQ1,
            'name': 'Quận 1 – DiaB Bến Nghé',
            'address': '33 Lê Thánh Tôn, Bến Nghé, Quận 1',
            'latitude': 10.7797,
            'longitude': 106.7019,
            'phone': null,
            'openingHours': 'T2–T7 07:30–17:00',
            'status': 'open',
            'nextAvailableAt': _at(2, 8, 0),
          },
        _branchAnPhu => {
            'id': _branchAnPhu,
            'name': 'Quận 2 – DiaB An Phú',
            'address': 'Tầng 4, 628 Võ Nguyên Giáp, An Phú, TP. Thủ Đức',
            'latitude': 10.8022,
            'longitude': 106.7466,
            'phone': null,
            'openingHours': 'T2–T6 08:00–17:00',
            'status': 'open',
            // No free slot in 30 days: "Hết lịch" (2d).
            'nextAvailableAt': null,
          },
        _ => {
            'id': _branchQ7,
            'name': 'Quận 7 – DiaB Phú Mỹ Hưng',
            'address': '25 Nguyễn Lương Bằng, Tân Phú, Quận 7',
            'latitude': 10.7297,
            'longitude': 106.7219,
            'phone': null,
            'openingHours': 'T2–T6 08:00–17:00',
            'status': 'temporarily_closed',
            'nextAvailableAt': null,
          },
      };

  Map<String, dynamic> _clinic(String id, {String? mode}) {
    final online = mode == 'online';
    if (id == _clinicWeight) {
      return {
        'id': _clinicWeight,
        'name': 'TT Cân nặng',
        'description': 'Trung tâm quản lý cân nặng DiaB',
        'logoUrl': null,
        'supportsOnline': true,
        'supportsOffline': true,
        'allowChooseDoctor': true,
        'basePrice': 500000,
        'defaultDurationMinutes': 30,
        'specialties': [
          {'id': _specialtyDiabetes, 'name': 'Đái tháo đường'},
          {'id': _specialtyNutrition, 'name': 'Dinh dưỡng'},
        ],
        'ratingAverage': 5.0,
        'ratingCount': 126,
        'nextOnlineAvailableAt': _at(1, 8, 0),
        'branches': online
            ? []
            : [
                for (final b in [_branchQ1, _branchQ2, _branchAnPhu, _branchQ7])
                  _branch(b),
              ],
      };
    }
    if (id == _clinicSolo) {
      // Offline, no branches (2j): picked straight from the list.
      return {
        'id': _clinicSolo,
        'name': 'Phòng khám Nội tiết Minh Anh',
        'description': null,
        'logoUrl': null,
        'supportsOnline': false,
        'supportsOffline': true,
        'allowChooseDoctor': true,
        'basePrice': 350000,
        'defaultDurationMinutes': 30,
        'specialties': [
          {'id': _specialtyDiabetes, 'name': 'Nội tiết'},
          {'id': _specialtyNutrition, 'name': 'Dinh dưỡng'},
        ],
        'ratingAverage': null,
        'ratingCount': 0,
        'nextOnlineAvailableAt': null,
        'branches': [],
      };
    }
    return {
      'id': _clinicEndo,
      'name': 'Phòng khám Nội tiết DiaB',
      'description': null,
      'logoUrl': null,
      'supportsOnline': true,
      'supportsOffline': false,
      'allowChooseDoctor': false,
      'basePrice': 400000,
      'defaultDurationMinutes': 20,
      'specialties': [
        {'id': _specialtyDiabetes, 'name': 'Đái tháo đường'},
      ],
      'ratingAverage': null,
      'ratingCount': 0,
      'nextOnlineAvailableAt': _at(2, 13, 30),
      'branches': [],
    };
  }

  Map<String, dynamic> _doctor(String id) => id == _doctorHa
      ? {
          'id': _doctorHa,
          'fullName': 'Nguyễn Thu Hà',
          'title': 'BS.',
          'displayName': 'BS. Nguyễn Thu Hà',
          'avatarUrl': null,
          'bio': 'Bác sĩ nội tiết, 14 năm điều trị đái tháo đường.',
          'yearsExperience': 14,
          'languages': ['Tiếng Việt', 'English'],
          'education': [
            {'major': 'Nội tiết', 'school': 'ĐH Y Dược TP.HCM'},
          ],
          'onlinePrice': 500000,
          'offlinePrice': 500000,
          'durationMinutes': 30,
          'specialties': [
            {'id': _specialtyDiabetes, 'name': 'Đái tháo đường'},
          ],
          'clinics': [
            {'id': _clinicWeight, 'name': 'TT Cân nặng'},
          ],
          'nextAvailableAt': _at(1, 13, 30),
          'nextSessions': [
            {'date': _date(1), 'period': 'afternoon', 'availableCount': 5},
            {'date': _date(2), 'period': 'morning', 'availableCount': 3},
            {'date': _date(3), 'period': 'morning', 'availableCount': 6},
          ],
          'visitedBefore': true,
          'ratingAverage': 4.5,
          'ratingCount': 2,
          'ratingLabel': 'Xuất sắc',
          'reviews': [
            {
              'score': 5,
              'label': 'Xuất sắc',
              'comment': 'Bác sĩ chuyên nghiệp, tư vấn rất chi tiết.',
              'createdAt': _at(-3, 9, 0),
            },
            {
              'score': 4,
              'label': 'Tốt',
              'comment': 'Bác sĩ giải thích dễ hiểu.',
              'createdAt': _at(-7, 15, 0),
            },
          ],
        }
      : {
          'id': _doctorMinh,
          'fullName': 'Trần Quang Minh',
          'title': 'ThS. BS.',
          'displayName': 'ThS. BS. Trần Quang Minh',
          'avatarUrl': null,
          'bio': null,
          'yearsExperience': 8,
          'languages': ['Tiếng Việt'],
          'education': [],
          'onlinePrice': 450000,
          'offlinePrice': 550000,
          'durationMinutes': 30,
          'specialties': [
            {'id': _specialtyNutrition, 'name': 'Dinh dưỡng'},
          ],
          'clinics': [
            {'id': _clinicWeight, 'name': 'TT Cân nặng'},
          ],
          'nextAvailableAt': _at(2, 8, 0),
          'nextSessions': [
            {'date': _date(2), 'period': 'morning', 'availableCount': 4},
          ],
          'visitedBefore': false,
          'ratingAverage': null,
          'ratingCount': 0,
          'ratingLabel': null,
          'reviews': [],
        };

  @override
  Future<dynamic> bootstrap() => _ok(() => {
        'specialties': _specialties,
        'config': _config,
        'version': 'mock-1',
        'serverTime': _iso(_clinicNow()),
      });

  @override
  Future<dynamic> specialties({String? mode}) => _ok(() => _specialties);

  @override
  Future<dynamic> clinics({String? specialtyId, String? mode}) => _ok(() {
        final ids = specialtyId == _specialtyNutrition
            ? [_clinicWeight]
            : [_clinicWeight, _clinicEndo, _clinicSolo];
        return ids
            .map((id) => _clinic(id, mode: mode))
            .where((c) =>
                mode == null ||
                (mode == 'online'
                    ? c['supportsOnline'] == true
                    : c['supportsOffline'] == true))
            .toList();
      });

  @override
  Future<dynamic> clinic(String id) => _ok(() => _clinic(id));

  @override
  Future<dynamic> doctors({
    String? clinicId,
    String? mode,
    String? branchId,
    String? specialtyId,
  }) =>
      _ok(() {
        if (clinicId == _clinicEndo) return <Map<String, dynamic>>[];
        if (specialtyId == _specialtyNutrition) return [_doctor(_doctorMinh)];
        return [_doctor(_doctorHa), _doctor(_doctorMinh)];
      });

  @override
  Future<dynamic> doctor(String id) => _ok(() => _doctor(id));

  @override
  Future<dynamic> slots({
    required String clinicId,
    required String mode,
    String? branchId,
    String? doctorId,
    String? from,
    int? days,
    String? excludeAppointmentId,
  }) =>
      _ok(() {
        final now = _clinicNow();
        final start = from != null
            ? DateTime.parse(from)
            : DateTime(now.year, now.month, now.day);
        final count = (days ?? 7).clamp(1, 30);
        final dayList = <Map<String, dynamic>>[];
        for (var d = 0; d < count; d++) {
          final day = DateTime(start.year, start.month, start.day + d);
          final slotList = <Map<String, dynamic>>[];
          if (day.weekday != DateTime.sunday) {
            for (final begin in _slotStarts(day)) {
              final end = begin.add(const Duration(minutes: 30));
              final past = !begin.isAfter(now);
              // Deterministic "full" slots so the grid looks lived-in.
              final full = !past &&
                  (branchId == _branchAnPhu ||
                      (begin.hour * 60 + begin.minute + d) % 7 == 0);
              final zoomFull = !past && !full && mode == 'online' && begin.hour == 10;
              slotList.add({
                'startAt': _iso(begin),
                'endAt': _iso(end),
                'available': !past && !full && !zoomFull,
                'unavailableReason': past
                    ? 'past'
                    : full
                        ? 'full'
                        : zoomFull
                            ? 'zoom_full'
                            : null,
                'branchId': mode == 'offline' ? (branchId ?? _branchQ2) : null,
                'availableDoctorCount': (!past && !full) ? 1 : 0,
              });
            }
          }
          dayList.add({
            'date': _dateOf(day),
            'hasAvailable': slotList.any((s) => s['available'] == true),
            'slots': slotList,
          });
        }
        final doctor = doctorId == null ? null : _doctor(doctorId);
        return {
          'clinicId': clinicId,
          'mode': mode,
          'doctorId': doctorId,
          'price': doctor == null
              ? _clinic(clinicId)['basePrice']
              : doctor[mode == 'online' ? 'onlinePrice' : 'offlinePrice'],
          'durationMinutes': 30,
          'days': dayList,
        };
      });

  /// 08:00–11:20 and 13:30–16:50, every 40 min (30 min visit + 10 min break).
  Iterable<DateTime> _slotStarts(DateTime day) sync* {
    for (final (h, m, until) in const [(8, 0, 12 * 60), (13, 30, 17 * 60)]) {
      for (var t = h * 60 + m; t + 30 <= until; t += 40) {
        yield DateTime(day.year, day.month, day.day, t ~/ 60, t % 60);
      }
    }
  }

  @override
  Future<dynamic> flow({String? mode, String? specialtyId, String? clinicId}) =>
      _ok(() {
        final online = mode == 'online';
        final skipsDoctor = clinicId == _clinicEndo;
        return {
          'askLocation': !online,
          'chooseClinic': true,
          'chooseBranch': !online,
          'doctorChoice': skipsDoctor ? 'off' : 'customer',
          'reason': 'optional',
          'payment': online,
          'steps': [
            'need',
            if (!online) 'location',
            'clinic',
            if (!online) 'branch',
            if (!skipsDoctor) 'doctor',
            'time',
            'reason',
            'review',
            if (online) 'payment',
          ],
        };
      });

  /// Two uses of a diabetes benefit; other needs pay as usual.
  int benefitLeft = 2;

  @override
  Future<dynamic> benefit({
    required String clinicId,
    required String mode,
    String? specialtyId,
    String? doctorId,
  }) =>
      _ok(() {
        final price = doctorId == null
            ? _clinic(clinicId)['basePrice']
            : _doctor(doctorId)[
                mode == 'online' ? 'onlinePrice' : 'offlinePrice'];
        final included = specialtyId == _specialtyDiabetes;
        final covered = included && benefitLeft > 0;
        return {
          'covered': covered,
          'reason': covered
              ? null
              : included
                  ? 'exhausted'
                  : 'not_included',
          'message': null,
          'benefit': covered
              ? {
                  'id': 'benefit-1',
                  'name': 'Khám Đái tháo đường',
                  'isUnlimited': false,
                  'remaining': benefitLeft,
                  'remainingAfter': benefitLeft - 1,
                  'expiresAt': '2027-01-31T23:59:59+07:00',
                }
              : null,
          'originalPrice': price,
          'payableAmount': covered ? 0 : price,
        };
      });

  // --------------------------------------------------------- appointments

  @override
  Future<dynamic> createAppointment(
          String idempotencyKey, CreateBookingAppointmentRequest body) =>
      _ok(() {
        final existing = _byIdempotencyKey[idempotencyKey];
        if (existing != null) return _withServerTime(_appointments[existing]!);

        final online = body.mode == 'online';
        final status = online && (body.expectedPrice ?? 1) > 0
            ? 'WAITING_PAYMENT'
            : body.doctorId == null
                ? 'WAITING_DOCTOR'
                : 'CONFIRMED';
        final start = DateTime.parse(body.startAt.substring(0, 19));
        final doctor = body.doctorId == null ? null : _doctor(body.doctorId!);
        final clinic = _clinic(body.clinicId);
        final branch = body.branchId == null ? null : _branch(body.branchId!);
        final now = _clinicNow();
        final id = 'appt-${++_sequence}';
        final appointment = <String, dynamic>{
          'id': id,
          'code': 'DK-${_ddMMyy(now)}-${_sequence.toString().padLeft(3, '0')}',
          'status': status,
          'statusLabel': _labels[status],
          'mode': body.mode,
          'startAt': body.startAt,
          'endAt': _iso(start.add(const Duration(minutes: 30))),
          'createdAt': _iso(now),
          'updatedAt': _iso(now),
          'clinic': {
            'id': clinic['id'],
            'name': clinic['name'],
            'logoUrl': clinic['logoUrl'],
          },
          'branch': branch == null
              ? null
              : {
                  'id': branch['id'],
                  'name': branch['name'],
                  'address': branch['address'],
                  'latitude': branch['latitude'],
                  'longitude': branch['longitude'],
                },
          'doctor': doctor == null
              ? null
              : {
                  'id': doctor['id'],
                  'displayName': doctor['displayName'],
                  'avatarUrl': doctor['avatarUrl'],
                  'specialtiesText': 'Nội tiết',
                },
          'patient': {
            'fullName': body.fullName ?? 'Khách hàng thử nghiệm',
            'phone': body.phone ?? '0900000000',
          },
          'note': body.note,
          'attachments': [],
          'price': body.expectedPrice ?? clinic['basePrice'],
          'benefit': body.useBenefit == true
              ? {'id': 'benefit-1', 'name': 'Khám Đái tháo đường'}
              : null,
          'paidAmount': 0,
          'holdExpiresAt':
              status == 'WAITING_PAYMENT' ? _iso(now.add(holdDuration)) : null,
          'canCancel': true,
          'canReschedule': status != 'WAITING_PAYMENT',
          'actionDeadline': _iso(start.subtract(const Duration(hours: 2))),
          'actionLocked': false,
          'video': null,
          'cancelReason': null,
        };
        if (body.useBenefit == true) benefitLeft--;
        _appointments[id] = appointment;
        _byIdempotencyKey[idempotencyKey] = id;
        return _withServerTime(appointment);
      });

  @override
  Future<dynamic> appointments({String? tab, String? cursor}) => _ok(() {
        final upcoming = tab != 'past';
        final items = _appointments.values
            .where((a) => _upcomingStatuses.contains(a['status']) == upcoming)
            .map(_withServerTime)
            .toList()
          ..sort((x, y) => upcoming
              ? (x['startAt'] as String).compareTo(y['startAt'] as String)
              : (y['startAt'] as String).compareTo(x['startAt'] as String));
        return {
          'items': items,
          'nextCursor': null,
          'serverTime': _iso(_clinicNow()),
        };
      });

  @override
  Future<dynamic> appointment(String id) => _ok(() => _withServerTime(_find(id)));

  @override
  Future<dynamic> reschedule(String id, RescheduleBookingRequest body) =>
      _ok(() {
        final a = _find(id);
        if (a['canReschedule'] != true) {
          throw _error(400, 'booking_action_locked');
        }
        final start = DateTime.parse(body.startAt.substring(0, 19));
        a
          ..['startAt'] = body.startAt
          ..['endAt'] = _iso(start.add(const Duration(minutes: 30)))
          ..['actionDeadline'] =
              _iso(start.subtract(const Duration(hours: 2)))
          ..['updatedAt'] = _iso(_clinicNow());
        return _withServerTime(a);
      });

  @override
  Future<dynamic> cancel(String id, CancelBookingRequest body) => _ok(() {
        final a = _find(id);
        if (a['canCancel'] != true) throw _error(400, 'booking_action_locked');
        final paid = (a['paidAmount'] as int? ?? 0) > 0;
        if (a['benefit'] != null) benefitLeft++;
        final status = paid ? 'REFUND_PENDING' : 'CANCELLED';
        a
          ..['status'] = status
          ..['statusLabel'] = _labels[status]
          ..['holdExpiresAt'] = null
          ..['canCancel'] = false
          ..['canReschedule'] = false
          ..['cancelCode'] = 'customer'
          ..['cancelReasonCode'] = body.reasonCode
          ..['cancelReason'] = body.reason
          ..['updatedAt'] = _iso(_clinicNow());
        return _withServerTime(a);
      });

  // ------------------------------------------------------ payment, photos

  /// What the next payments end with (`paid` | `failed` | `pending`), after
  /// [paymentPendingPolls] answers of "pending".
  String paymentOutcome = 'paid';
  int paymentPendingPolls = 1;

  /// How long an online booking keeps its time.
  Duration holdDuration = const Duration(minutes: 10);

  final Map<String, ({String txnRef, int polls})> _payments = {};

  void _releaseIfHoldOver(Map<String, dynamic> a) {
    final hold = a['holdExpiresAt'] as String?;
    if (a['status'] != 'WAITING_PAYMENT' || hold == null) return;
    if (DateTime.parse(hold.substring(0, 19)).isAfter(_clinicNow())) return;
    a
      ..['status'] = 'CANCELLED'
      ..['statusLabel'] = _labels['CANCELLED']
      ..['holdExpiresAt'] = null
      ..['canCancel'] = false
      ..['cancelCode'] = 'hold_expired';
  }

  @override
  Future<dynamic> paymentUrl(String id) => _ok(() {
        final a = _find(id);
        _releaseIfHoldOver(a);
        if (a['status'] != 'WAITING_PAYMENT') {
          throw _error(409, 'booking_conflict');
        }
        final txnRef = 'BKMOCK${++_sequence}';
        _payments[id] = (txnRef: txnRef, polls: 0);
        return {
          // Unsigned: the real gateway only shows its error page for it.
          'paymentUrl': 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html'
              '?vnp_TxnRef=$txnRef',
          'txnRef': txnRef,
          'expiresAt': a['holdExpiresAt'],
        };
      });

  @override
  Future<dynamic> paymentState(String id) => _ok(() {
        final a = _find(id);
        _releaseIfHoldOver(a);
        final payment = _payments[id];
        var result = 'pending';
        if (payment != null) {
          _payments[id] = (txnRef: payment.txnRef, polls: payment.polls + 1);
          if (payment.polls >= paymentPendingPolls) result = paymentOutcome;
        }
        if (result == 'paid' && a['status'] == 'WAITING_PAYMENT') {
          final status = a['doctor'] == null ? 'WAITING_DOCTOR' : 'CONFIRMED';
          a
            ..['status'] = status
            ..['statusLabel'] = _labels[status]
            ..['paidAmount'] = a['price']
            ..['holdExpiresAt'] = null
            ..['canReschedule'] = true;
        }
        return {
          'appointmentId': id,
          'confirming': payment != null && result == 'pending',
          'holdExpiresAt': a['holdExpiresAt'],
          'serverTime': _iso(_clinicNow()),
          'lastPayment': payment == null
              ? null
              : {
                  'txnRef': payment.txnRef,
                  'result': result,
                  'responseCode': switch (result) {
                    'paid' => '00',
                    'failed' => '24',
                    _ => null,
                  },
                },
        };
      });

  @override
  Future<dynamic> uploadImage(String path,
      {void Function(int sent, int total)? onProgress}) async {
    const steps = 5;
    for (var i = 1; i <= steps; i++) {
      if (latency > Duration.zero) await Future<void>.delayed(latency);
      onProgress?.call(i, steps);
    }
    return _ok(() => {'url': 'https://mock.invalid/photo-${++_sequence}.jpg'});
  }

  static const _upcomingStatuses = {
    'WAITING_PAYMENT',
    'WAITING_CONFIRM',
    'WAITING_DOCTOR',
    'CONFIRMED',
    'IN_PROGRESS',
  };

  static const _labels = {
    'WAITING_PAYMENT': 'Chờ thanh toán',
    'WAITING_CONFIRM': 'Chờ xác nhận',
    'WAITING_DOCTOR': 'Chờ xếp bác sĩ',
    'CONFIRMED': 'Đã xác nhận',
    'CANCELLED': 'Đã huỷ',
    'REFUND_PENDING': 'Đã huỷ',
  };

  /// Overwrites fields of a booked appointment, to reach the states only the
  /// clinic can set (`IN_PROGRESS`, `NO_SHOW`, locked...).
  void patchAppointment(String id, Map<String, dynamic> fields) =>
      _find(id).addAll(fields);

  Map<String, dynamic> _find(String id) {
    final a = _appointments[id];
    if (a == null) throw _error(404, 'booking_not_found');
    return a;
  }

  Map<String, dynamic> _withServerTime(Map<String, dynamic> a) =>
      {...a, 'serverTime': _iso(_clinicNow())};

  // -------------------------------------------------------------- helpers

  Future<Map<String, dynamic>> _ok(Object? Function() build) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final failure = _nextFailure;
    if (failure != null) {
      _nextFailure = null;
      throw _error(failure.status, failure.code, data: failure.data);
    }
    return {
      'meta': {'success': true},
      'data': build(),
    };
  }

  DioException _error(int status, String code, {Map<String, dynamic>? data}) {
    final options = RequestOptions(path: 'mock');
    return DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: options,
        statusCode: status,
        data: {
          'meta': {'success': false},
          'error': {'code': code, 'message': 'Lỗi giả lập: $code', 'data': data},
        },
      ),
    );
  }

  /// Clinic wall-clock now (+07:00), whatever the device time zone.
  DateTime _clinicNow() {
    final utc = _now().toUtc().add(const Duration(hours: 7));
    return DateTime(utc.year, utc.month, utc.day, utc.hour, utc.minute,
        utc.second);
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  String _dateOf(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  String _ddMMyy(DateTime d) =>
      '${_two(d.day)}${_two(d.month)}${_two(d.year % 100)}';

  String _iso(DateTime d) =>
      '${_dateOf(d)}T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}+07:00';

  String _date(int daysFromToday) {
    final n = _clinicNow();
    return _dateOf(DateTime(n.year, n.month, n.day + daysFromToday));
  }

  String _at(int daysFromToday, int hour, int minute) {
    final n = _clinicNow();
    return _iso(DateTime(n.year, n.month, n.day + daysFromToday, hour, minute));
  }
}
