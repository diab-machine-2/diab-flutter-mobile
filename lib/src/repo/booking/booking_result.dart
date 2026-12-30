import 'dart:io';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/utils/const.dart';

/// Outcome of a [BookingRepository] call. Never thrown: callers switch on it.
sealed class BookingResult<T> {
  const BookingResult();

  T? get dataOrNull => switch (this) {
        BookingSuccess<T>(:final data) => data,
        BookingError<T>() => null,
      };

  BookingFailure? get failureOrNull => switch (this) {
        BookingSuccess<T>() => null,
        BookingError<T>(:final failure) => failure,
      };
}

final class BookingSuccess<T> extends BookingResult<T> {
  const BookingSuccess(this.data, {this.fromCache = false});

  final T data;

  /// Served from memory without a request (still inside its TTL).
  final bool fromCache;
}

final class BookingError<T> extends BookingResult<T> {
  const BookingError(this.failure);

  final BookingFailure failure;
}

enum BookingFailureKind {
  /// No connection: keep what's on screen, show the offline banner.
  network,
  timeout,

  /// 401 after the token refresh already failed.
  unauthorized,

  /// The backend refused with an `error.code` (4xx).
  business,

  /// 5xx or an unreadable response.
  server,
  cancelled,
  unexpected,
}

/// A failed booking call, keeping the backend's `error.code`, which the
/// app-wide `NetworkExceptions` drops (409 slot taken vs price changed vs
/// version conflict need different screens).
class BookingFailure implements Exception {
  const BookingFailure({
    required this.kind,
    this.statusCode,
    this.code,
    this.serverMessage,
    this.data,
  });

  final BookingFailureKind kind;
  final int? statusCode;

  /// `booking_slot_taken`, `booking_price_changed`… (BE error table).
  final String? code;

  /// Backend `error.message`: Vietnamese only, shown just for unknown codes
  /// under the `vi` locale.
  final String? serverMessage;

  /// Backend `error.data`, e.g. `{ "newPrice": 550000 }`.
  final Map<String, dynamic>? data;

  static const slotTaken = 'booking_slot_taken';

  /// The user already has another appointment at that time.
  static const customerOverlap = 'booking_customer_overlap';
  static const priceChanged = 'booking_price_changed';
  static const conflict = 'booking_conflict';

  /// Booked with `useBenefit`, but the bundle no longer covers it: nothing
  /// was booked, [newPrice] is what it costs without.
  static const benefitUnavailable = 'booking_benefit_unavailable';
  static const actionLocked = 'booking_action_locked';
  static const otherPhone = 'booking_other_phone';
  static const notFound = 'booking_not_found';
  static const tooManyHolds = 'booking_too_many_holds';
  static const timesheetUnavailable = 'booking_timesheet_unavailable';
  static const invalid = 'booking_invalid';
  static const paymentUnavailable = 'booking_payment_unavailable';

  bool get isOffline =>
      kind == BookingFailureKind.network || kind == BookingFailureKind.timeout;

  /// Worth a "Thử lại" button (the same call may succeed later). Any 5xx
  /// counts, coded or not: `booking_error` is a 500 the server can't explain.
  bool get isRetryable =>
      isOffline ||
      kind == BookingFailureKind.server ||
      (statusCode ?? 0) >= 500 ||
      code == timesheetUnavailable;

  /// The server may have done the work although no usable answer came back,
  /// so a resend must carry the same Idempotency-Key.
  bool get isOutcomeUnknown =>
      (statusCode ?? 0) >= 500 ||
      switch (kind) {
        BookingFailureKind.network ||
        BookingFailureKind.timeout ||
        BookingFailureKind.server ||
        BookingFailureKind.cancelled ||
        BookingFailureKind.unexpected =>
          true,
        BookingFailureKind.unauthorized || BookingFailureKind.business => false,
      };

  /// `error.data.newPrice` of [priceChanged] and [benefitUnavailable].
  int? get newPrice => (data?['newPrice'] as num?)?.toInt();

  /// `error.data.retryAfterSeconds` of [tooManyHolds] when a payment link was
  /// asked for too often; null when there is nothing to wait for.
  int? get retryAfterSeconds {
    final seconds = (data?['retryAfterSeconds'] as num?)?.ceil() ?? 0;
    return seconds > 0 ? seconds : null;
  }

  /// Includes a connection dropped before the answer arrived, which dio
  /// reports as `unknown` with an [HttpException].
  static bool _isConnectionError(Object? error) =>
      error is SocketException ||
      error is HttpException ||
      error is TlsException;

  /// Parses whatever a booking call threw.
  factory BookingFailure.from(Object error) {
    if (error is BookingFailure) return error;
    if (error is DioException) return BookingFailure._fromDio(error);
    if (_isConnectionError(error)) {
      return const BookingFailure(kind: BookingFailureKind.network);
    }
    return const BookingFailure(kind: BookingFailureKind.unexpected);
  }

  /// A `{ meta, error }` body, from an error status or a 200 whose
  /// `meta.success` is false.
  factory BookingFailure.fromBody(dynamic body, int? statusCode) {
    final error = body is Map ? body['error'] : null;
    final code = error is Map ? error['code']?.toString() : null;
    final message = error is Map ? error['message']?.toString() : null;
    final data = error is Map && error['data'] is Map
        ? Map<String, dynamic>.from(error['data'] as Map)
        : null;
    final BookingFailureKind kind;
    if (statusCode == 401) {
      kind = BookingFailureKind.unauthorized;
    } else if (statusCode != null && statusCode >= 500 && code == null) {
      kind = BookingFailureKind.server;
    } else if (code != null) {
      kind = BookingFailureKind.business;
    } else if (statusCode != null && statusCode >= 500) {
      kind = BookingFailureKind.server;
    } else {
      kind = BookingFailureKind.unexpected;
    }
    return BookingFailure(
      kind: kind,
      statusCode: statusCode,
      code: code,
      serverMessage: message,
      data: data,
    );
  }

  factory BookingFailure._fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const BookingFailure(kind: BookingFailureKind.timeout);
      case DioExceptionType.connectionError:
        return const BookingFailure(kind: BookingFailureKind.network);
      case DioExceptionType.cancel:
        return const BookingFailure(kind: BookingFailureKind.cancelled);
      case DioExceptionType.badResponse:
        return BookingFailure.fromBody(
            e.response?.data, e.response?.statusCode);
      case DioExceptionType.badCertificate:
        return const BookingFailure(kind: BookingFailureKind.network);
      case DioExceptionType.unknown:
        return BookingFailure(
          kind: _isConnectionError(e.error)
              ? BookingFailureKind.network
              : BookingFailureKind.unexpected,
        );
    }
  }

  /// Text for a snackbar / error state. Known codes use the app's own
  /// strings (both locales); screens with a dedicated state (5c slot taken,
  /// price changed dialog) should branch on [code] instead.
  String get displayMessage {
    switch (code) {
      case customerOverlap:
        // The server names the other appointment (code and time).
        return _vietnameseMessage ?? R.string.booking_err_customer_overlap.tr();
      case slotTaken:
        return R.string.booking_err_slot_taken.tr();
      case priceChanged:
        return R.string.booking_err_price_changed.tr();
      case conflict:
        return R.string.booking_err_conflict.tr();
      case actionLocked:
        return R.string.booking_err_action_locked.tr();
      case otherPhone:
        return R.string.booking_err_other_phone.tr();
      case notFound:
        return R.string.booking_err_not_found.tr();
      case tooManyHolds:
        return R.string.booking_err_too_many_holds.tr();
      case timesheetUnavailable:
        return R.string.booking_err_schedule_unavailable.tr();
      case paymentUnavailable:
        return R.string.booking_err_payment_unavailable.tr();
    }
    switch (kind) {
      case BookingFailureKind.network:
      case BookingFailureKind.timeout:
        return R.string.error_no_network_connection.tr();
      case BookingFailureKind.business:
        return _vietnameseMessage ?? R.string.error_system_problem.tr();
      case BookingFailureKind.unauthorized:
      case BookingFailureKind.server:
      case BookingFailureKind.cancelled:
      case BookingFailureKind.unexpected:
        return R.string.error_system_problem.tr();
    }
  }

  /// [serverMessage], unless the app is in English.
  String? get _vietnameseMessage {
    final message = serverMessage ?? '';
    return message.isEmpty || appPreference.appLanguage == Const.EN
        ? null
        : message;
  }

  @override
  String toString() =>
      'BookingFailure(kind: $kind, status: $statusCode, code: $code)';
}
