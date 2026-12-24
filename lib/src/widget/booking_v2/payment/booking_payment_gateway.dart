import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:medical/src/utils/utils.dart';

/// How the user came back from the gateway. Only a hint on how long to wait:
/// the server alone says whether the visit is paid (BE doc 22/12).
enum BookingGatewayReturn {
  /// VNPAY said it went through.
  success,

  /// Closed or cancelled by the user (code 24, or the system back button).
  cancelled,

  failed,

  /// Back from a bank app with no word from VNPAY.
  unknown,
}

abstract interface class BookingPaymentGateway {
  /// Opens [paymentUrl] and completes once the user is back. Throws when the
  /// gateway can't be opened.
  Future<BookingGatewayReturn> open(String paymentUrl);
}

/// The gateway HF5 uses. Tests and previews swap it.
BookingPaymentGateway Function() bookingPaymentGateway =
    BookingVnpayGateway.new;

/// VNPAY's native SDK, over the channel the previous booking flow uses
/// (`MainActivity.java`, `AppDelegate.swift`).
class BookingVnpayGateway implements BookingPaymentGateway {
  BookingVnpayGateway({this.settle = const Duration(seconds: 2)});

  static const _channel = MethodChannel('paymentGateway');

  /// VNPAY's return link must reach the native side with this scheme.
  static const _scheme = 'diabvnpay';

  static const _codeSuccess = 0;
  static const _codeBankApp = 10;
  static const _codeCancelled = 24;

  /// After the app is back on screen, how long its answer may still take.
  final Duration settle;

  @override
  Future<BookingGatewayReturn> open(String paymentUrl) async {
    final done = Completer<BookingGatewayReturn>();
    void complete(BookingGatewayReturn value) {
      if (!done.isCompleted) done.complete(value);
    }

    // The SDK says nothing when it is closed with the system back button
    // (seen on Android, 22/12): coming back without a bank app in between is
    // a cancel. After a bank app the payment may be on its way.
    var bankApp = false;

    // On iOS the SDK is a screen of this app, so coming back to the app may
    // only mean coming back to the SDK, unless a bank app took over.
    var resumeMeansReturn = defaultTargetPlatform == TargetPlatform.android;
    var left = false;
    Timer? settling;

    _channel.setMethodCallHandler((call) async {
      if (call.method != 'PaymentBack') return;
      final arguments = call.arguments;
      final code = arguments is Map ? arguments['resultCode'] : null;
      switch (code) {
        case _codeBankApp:
          // Paying in the bank app: the answer comes with the return link,
          // or not at all.
          bankApp = true;
          resumeMeansReturn = true;
        case _codeSuccess:
          complete(BookingGatewayReturn.success);
        case _codeCancelled:
          complete(BookingGatewayReturn.cancelled);
        default:
          complete(BookingGatewayReturn.failed);
      }
    });
    final lifecycle = AppLifecycleListener(onStateChange: (state) {
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden) {
        left = true;
        settling?.cancel();
      } else if (state == AppLifecycleState.resumed &&
          left &&
          resumeMeansReturn) {
        settling?.cancel();
        settling = Timer(
            settle,
            () => complete(bankApp
                ? BookingGatewayReturn.unknown
                : BookingGatewayReturn.cancelled));
      }
    });
    try {
      final uri = Uri.tryParse(paymentUrl);
      final sandbox =
          uri?.host.contains('sandbox') ?? Utils.isSandboxVnPay;
      await _channel.invokeMethod<void>('openSDK', {
        'url': paymentUrl,
        // The server signed the URL with it; no copy in Remote Config needed.
        'tmnCode': uri?.queryParameters['vnp_TmnCode'] ?? '',
        'scheme': _scheme,
        'isSandbox': sandbox,
        // AppDelegate.swift reads this spelling, and defaults to sandbox.
        'isSandBox': sandbox,
      });
      return await done.future;
    } finally {
      settling?.cancel();
      lifecycle.dispose();
      _channel.setMethodCallHandler(null);
    }
  }
}
