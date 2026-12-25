import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_zoom_meeting/zoom_options.dart';
import 'package:flutter_zoom_meeting/zoom_view.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/branchio_link_config.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/zoom_token_response.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:permission_handler/permission_handler.dart';

/// Tells, from the meeting statuses of one join, whether Zoom turned the user
/// away before they got in. Leaving, or being cut off once inside, is neither.
class ZoomJoinWatch {
  bool _wasInside = false;

  bool isRefused(String status) {
    if (status == "MEETING_STATUS_INMEETING") _wasInside = true;
    return status == "MEETING_STATUS_FAILED" && !_wasInside;
  }
}

class ZoomService {
  void launchZoom(
    String roomId,
    String displayName,
    BuildContext context,
  ) async {
    bool ok = await grantPermission();
    if (!ok) {
      return;
    }

    MeetingArguments? args = await generateMeetingArgument(roomId, displayName);
    if (args == null) {
      BotToast.showText(text: "Lỗi kết nối");
      return;
    }

    Navigator.pushNamed(
      context,
      NavigatorName.meeting_wait_room,
      arguments: args,
    );
  }

  /// [onJoinFailed] runs at most once, when the user could not get in; the
  /// caller then says so itself, in place of the toasts here.
  Future<void> launchZoomMeeting(
    String meetingID,
    String password, {
    VoidCallback? onJoinFailed,
  }) async {
    bool ok = await grantPermission();
    if (!ok) {
      return;
    }

    bool reported = false;
    void joinFailed({String? toast}) {
      if (onJoinFailed == null) {
        if (toast != null) BotToast.showText(text: toast);
      } else if (!reported) {
        reported = true;
        onJoinFailed();
      }
    }

    try {
      BotToast.showLoading();

      String username = AppSettings.userInfo?.fullName ?? "Test Meeting";
      String jwtToken = _generateToken(username);

      if (kDebugMode) {
        print("[Zoom service] jwtToken $jwtToken");
        print("[Zoom Service] Meeting ID: $meetingID");
        print("[Zoom Service] Password: $password");
        print("[Zoom Service] Preparing to initialize Zoom SDK");
        print("[Zoom Service] Meeting ID: $meetingID");
        print("[Zoom Service] Username: $username");
        print("[Zoom Service] JWT Token length: ${jwtToken.length}");
      }

      ZoomOptions zoomOptions = ZoomOptions(
        domain: "zoom.us",
        jwtToken: jwtToken,
      );

      final meetingOptions = ZoomMeetingOptions(
        // zoomAccessToken:zoomAccessToken,
        meetingId: meetingID,
        meetingPassword: password,
        displayName: username,

        /// pass meeting password for join meeting only
        disableDialIn: "true",
        disableDrive: "true",
        disableTitlebar: "false",
        viewOptions: "true",
        autoConnectInternetAudio: "true",
        // muteAudioWhenJoinMeeting: "true",
        meetingInviteHidden: "true",
        meetingInviteUrlHidden: "true",
        meetingShareHidden: "true",
        recordButtonHidden: "true",
        meetingPasswordHidden: "true",
        enableMinimizeMeeting: "false",
      );

      final zoom = ZoomView();

      // Add timeout and better error handling for method channel calls
      // Increased timeout to 30 seconds as Zoom SDK 6.6.0 initialization can take longer
      List<dynamic> results;
      try {
        if (kDebugMode) {
          print("[Zoom Init] Starting initialization with JWT token...");
        }
        results = await zoom.initZoom(zoomOptions).timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            if (kDebugMode) {
              print(
                  "[Zoom Init] Timeout after 30 seconds - SDK may be hanging");
            }
            throw TimeoutException(
                'Zoom SDK initialization timed out after 30 seconds');
          },
        );
        if (kDebugMode) {
          print("[Zoom Init] Initialization result: $results");
        }
      } catch (e) {
        if (kDebugMode) {
          print("[Init Zoom Error] : $e");
        }
        TrackingManager.recordError(e, null);
        rethrow;
      }

      if (results.isNotEmpty && results[0] == 0) {
        final watch = ZoomJoinWatch();
        // Set up meeting status listener with error handling
        zoom.onMeetingStatus().listen(
          (status) {
            if (kDebugMode) {
              print("[Meeting Status Stream] : " +
                  (status.isNotEmpty ? status[0] : "unknown") +
                  " - " +
                  (status.length > 1 ? status[1] : "no message"));
            }
            if (status.isNotEmpty && watch.isRefused(status[0])) {
              joinFailed();
            }
            if (status.isNotEmpty && _isMeetingEnded(status[0])) {
              _unInitialize();
              if (kDebugMode) {
                print("[Meeting Status] :- Ended");
              }
            }
          },
          onError: (error) {
            if (kDebugMode) {
              print("[Meeting Status Stream Error] : $error");
            }
            TrackingManager.recordError(error, null);
          },
        );

        if (kDebugMode) {
          print("listen on event channel");
        }

        // Join meeting with timeout
        try {
          final joinMeetingResult =
              await zoom.joinMeeting(meetingOptions).timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              if (kDebugMode) {
                print("[Zoom Join] Timeout after 15 seconds");
              }
              throw TimeoutException('Join meeting timed out');
            },
          );
          if (kDebugMode) {
            print("[Join Meeting Result] : $joinMeetingResult");
          }
          if (joinMeetingResult == false) joinFailed();
        } catch (error) {
          if (kDebugMode) {
            print("[Join Meeting Error] : $error");
          }
          TrackingManager.recordError(error, null);
          joinFailed(toast: "Lỗi kết nối cuộc họp");
          // Don't rethrow here - let the outer catch handle it
        }
      } else {
        if (kDebugMode) {
          print("[Error] : $results");
        }
        throw Exception("Zoom SDK initialization failed: $results");
      }
    } catch (e, s) {
      print("$e, $s");
      TrackingManager.recordError(e, s);
      joinFailed(toast: "Lỗi kết nối");
    } finally {
      BotToast.closeAllLoading();
    }
  }

  Future<bool> returnToMeeting() async {
    try {
      final zoom = ZoomView();
      final result = await zoom.returnToMeeting();
      if (kDebugMode) {
        print("[Return To Meeting]: $result");
      }
      return result;
    } catch (e, s) {
      print("Error returning to meeting: $e, $s");
      TrackingManager.recordError(e, s);
      return false;
    }
  }

  String _generateToken(String username) {
    const Map configs = {
      'ZOOM_SDK_KEY': 'NKVBsW7GQNij99U4d0r2Ug',
      'ZOOM_SDK_SECRET': 'bn5QLW7Ed40RpoqGZW3iuGOkyZIC9j0C',
    };

    try {
      var iat = DateTime.now();
      var exp = DateTime.now().add(Duration(days: 2));
      final jwt = JWT(
        {
          'appKey': configs["ZOOM_SDK_KEY"],
          'iat': (iat.millisecondsSinceEpoch / 1000).round(),
          'exp': (exp.millisecondsSinceEpoch / 1000).round(),
          'tokenExp': (exp.millisecondsSinceEpoch / 1000).round(),
          // 'version': 1,
          // 'user_identity': username,
          // 'role_type': 0,
          // 'cloud_recording_option': 0,
        },
      );
      var token = jwt.sign(SecretKey(configs["ZOOM_SDK_SECRET"]));
      return token;
    } catch (e, s) {
      print("$e, $s");
      throw e;
    }
  }

  bool _isMeetingEnded(String status) {
    bool result = false;

    if (Platform.isAndroid) {
      result = status == "MEETING_STATUS_DISCONNECTING" ||
          status == "MEETING_STATUS_FAILED";
    } else {
      result = status == "MEETING_STATUS_IDLE";
    }

    return result;
  }

  Future<List<dynamic>> getMeetingStatus() async {
    try {
      final zoom = ZoomView();
      final status =
          await zoom.meetingStatus().timeout(const Duration(seconds: 5));
      if (kDebugMode) {
        print("[Meeting Status]: $status");
      }
      return status;
    } catch (e, s) {
      print("Error getting meeting status: $e, $s");
      TrackingManager.recordError(e, s);
      return ["MEETING_STATUS_UNKNOWN", "No status available"];
    }
  }

  void _unInitialize() async {
    final zoom = ZoomView();
    await zoom.unInitialize();
    BranchioLinkConfig.instance.lastMeetingEndTime = DateTime.now();
    BranchioLinkConfig.instance.removeMeetingId();
  }

  Future<MeetingArguments?> generateMeetingArgument(
      String roomId, String displayName) async {
    final response = await AppRepository()
        .getZoomToken(roomId: roomId, displayName: displayName);
    final result = response.when(
        success: (ZoomTokenResponse data) => data, failure: (e) => null);
    if (result == null) {
      return null;
    }

    return MeetingArguments(
      token: result.token,
      sessionName: result.sessionName,
      displayName: result.displayName ?? displayName,
      sessionIdleTimeoutMins: result.sessionIdleTimeoutMins,
      sessionPassword: result.sessionPassword,
    );
  }

  /// At least microphone permission is required to join a meeting
  Future<bool> grantPermission() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }
    Map<String, List<Permission>> platformPermissions = {
      "ios": [
        Permission.camera,
        Permission.microphone,
      ],
      "android": [
        Permission.camera,
        Permission.microphone,
        Permission.bluetoothConnect,
        Permission.phone,
        Permission.storage,
      ],
    };

    List<Permission> permissions = (Platform.isAndroid
        ? platformPermissions["android"]
        : platformPermissions["ios"])!;
    Map<Permission, PermissionStatus> statuses = await permissions.request();
    // at least microphone permission is granted
    bool microGranted =
        statuses[Permission.microphone] == PermissionStatus.granted;

    // log if any permission is denied
    if (statuses.isNotEmpty &&
        statuses.entries.any((e) => e.value == PermissionStatus.denied)) {
      final entries = statuses.entries;
      String message = "Permissions " +
          entries
              .map((e) => "${e.key.toString()}=${e.value.isGranted}")
              .join(", ");
      TrackingManager.recordError(Exception(message), null);
    }

    if (!microGranted) {
      await openAppSettings();
      return false;
    }
    return microGranted;
  }
}

class MeetingArguments {
  final String token;
  final String sessionName;
  final String displayName;
  final String sessionPassword;
  final String sessionIdleTimeoutMins;

  bool isCameraOn = false;
  bool isCameraInitializedFailed = false;
  bool isMicOn = false;
  bool isMicInitializedFailed = false;

  MeetingArguments({
    required this.token,
    required this.sessionName,
    required this.displayName,
    required this.sessionPassword,
    required this.sessionIdleTimeoutMins,
  });
}
