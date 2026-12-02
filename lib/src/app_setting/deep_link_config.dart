import 'dart:async';
import 'package:flutter/services.dart' show PlatformException;
import 'package:medical/src/app_setting/dynamic_link_config.dart';
import 'package:medical/src/chc/chc_link_handler.dart';
import 'package:app_links/app_links.dart';

class DeepLinkConfig {
  DeepLinkConfig._privateConstructor();
  static final DeepLinkConfig instance = DeepLinkConfig._privateConstructor();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription? _subLink;

  String? sharedCode;

  static void setUpHandleDeepLink(
      {required Function(String? code) onHaveLink}) {
    instance._subLink = instance._appLinks.uriLinkStream.listen((Uri? uri) {
      if (uri == null) return;
      // Link CHC do ChcLinkHandler (cùng nghe stream này) xử lý; không được
      // coi là mã chia sẻ hồ sơ/mã giới thiệu (6 ký tự cuối của token).
      if (ChcLinkHandler.instance.isChcLink(uri)) return;
      String link = uri.toString();
      bool haveMeetLink = _tryCaptureMeetLink(link);
      if (haveMeetLink) return;
      bool ignorePatterns = instance._branchioIgnorePatterns(link);
      if (ignorePatterns) return;
      if (!link.contains("click.diab.com.vn") &&
          !link.contains("referralCode") &&
          !link.contains("activityId") &&
          !link.contains("lessonId") &&
          !link.contains("calendar") &&
          !link.contains('diabvnpay')) {
        onHaveLink(getShareCodeFromUrl(link));
      }
      // else if (!link.contains("click.diab.com.vn") &&
      //     !link.contains("referralCode") &&
      //     !link.contains("activityId") &&
      //     !link.contains("lessonId") &&
      //     !link.contains("calendar")) {
      //   if (Platform.isAndroid) {
      //     DynamicLinkConfig.instance.progressDynamicLink(uri);
      //   }
      // }
    });
  }

  Future<String?> getInitLink() async {
    try {
      final Uri? initialUri = await _appLinks.getInitialLink();
      if (initialUri == null) return null;
      // Link CHC (T-332): xếp hàng mở màn CHC, không coi là mã chia sẻ.
      if (ChcLinkHandler.instance.handleUri(initialUri, coldStart: true)) {
        return null;
      }
      String initialLink = initialUri.toString();
      bool haveMeetLink = _tryCaptureMeetLink(initialLink);
      if (haveMeetLink) return null;
      bool ignorePatterns = instance._branchioIgnorePatterns(initialLink);
      if (ignorePatterns) return null;
      if (!initialLink.contains("click.diab.com.vn") &&
          !initialLink.contains("referralCode") &&
          !initialLink.contains("calendar") &&
          !initialLink.contains('diabvnpay')) {
        sharedCode = getShareCodeFromUrl(initialLink);
        return sharedCode;
      }
    } on PlatformException {
    } catch (e) {
      // Handle any other exceptions
    }
    return null;
  }

  static bool _tryCaptureMeetLink(String? link) {
    if (link != null && link.contains('meet.diab.com.vn')) {
      // for e.g: https://meet.diab.com.vn/room001?p=1222
      DynamicLinkConfig.instance.progressDynamicLink(Uri.parse(link));
      return true;
    }
    return false;
  }

  bool _branchioIgnorePatterns(String url) {
    final knownPatterns = [
      "branchdiab://",
      "app.diab.com.vn",
      "diabvn.app.link",
      "diabvn-alternate.app.link",
      "diabvn.app-test.link",
    ];
    if (knownPatterns.any((element) => url.contains(element))) {
      return true;
    }
    return false;
  }

  // Future<void> handleDeepLink() async {
  //   _subLink = linkStream.listen((String? link) {
  //   }, onError: (err) {});

  //   _subUni = uriLinkStream.listen((Uri? uri) {
  //   }, onError: (err) {});
  // }

  void dispose() {
    _subLink?.cancel();
  }

  static String getShareCodeFromUrl(String? url) {
    if (url == null) return '';
    String test = url.substring(url.length - 6, url.length);
    return test;
  }
}
