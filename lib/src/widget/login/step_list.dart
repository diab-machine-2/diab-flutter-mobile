import 'dart:async';
import 'dart:developer';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/branchio_link_config.dart';
import 'package:medical/src/app_setting/deep_link_config.dart';
import 'package:medical/src/modal/error/error_model.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/repo/login/login_client.dart';
import 'package:medical/src/repo/user/user_client.dart';
import 'package:medical/src/service/zalo_service.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:medical/src/widget/login/routing.dart';
import 'package:medical/src/widget/home/widget/sync_modal.dart';
import 'package:medical/src/widgets/button_language_picker.dart';
import 'package:medical/src/widgets/gap_widget.dart';
import 'package:medical/src/widgets/spacing_row.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'widgets/social_login_section.dart';

enum _LoginZaloProgress { none, inprogress, gottoken }

class StepListController extends StatefulWidget {
  const StepListController(this.sharedCode);
  final String sharedCode;
  final String screenName = "stepList";
  @override
  _StepListControllerState createState() => _StepListControllerState();
}

class _StepListControllerState extends State<StepListController>
    with Observer, WidgetsBindingObserver {
  final PageController pageController = PageController();

  var currentPage = 0;
  int _retry = 0;
  _LoginZaloProgress _loginZaloProgress = _LoginZaloProgress.none;

  /// A tap starts a Zalo login session; within it the resume handler may
  /// start one extra attempt when the first looks lost. Whichever attempt
  /// gets a token first wins, the others are ignored, so two attempts never
  /// both log in.
  int _zaloSession = 0;
  int _zaloAttempt = 0;
  bool _zaloSessionHandled = false;

  /// Set while the user is away in Zalo, so a login whose result died with
  /// the process (app killed while in Zalo) can finish on relaunch.
  static const _zaloPendingKey = 'zalo_login_pending_at';
  static const _zaloPendingMaxAge = Duration(minutes: 3);

  /// How long after returning from Zalo the token exchange may take before
  /// the attempt counts as lost. Long enough for a slow network, so a
  /// working login isn't sent to Zalo a second time.
  static const _zaloLostAfterResume = Duration(seconds: 3);

  String name = '';

  var data = [
    // {
    //   'name': R.string.dong_hanh_va_se_chia,
    //   'image': R.drawable.img_step1,
    //   'text': R.string.dong_hanh_va_se_chia_description,
    // },
    // {
    //   'name': R.string.hieu_de_yeu_ban_than_hon,
    //   'image': R.drawable.img_step2,
    //   'text': R.string.hieu_de_yeu_ban_than_hon_description,
    // },
    // {
    //   'name': R.string.va_khong_chi_co_ban,
    //   'image': R.drawable.img_step3,
    //   'text': R.string.va_khong_chi_co_ban_description,
    // }
    {
      'name': 'Thư viện bài học',
      'image': R.drawable.img_step1,
      'text': 'Cung cấp kiến thức bệnh lý, dinh dưỡng, vận động',
    },
    {
      'name': 'Nhật ký sức khoẻ',
      'image': R.drawable.img_step2,
      'text':
          'Theo dõi, quản lý và chia sẻ các chỉ số sức khỏe cho bác sĩ, chuyên gia',
    },
    {
      'name': 'Hỏi đáp cùng bác sĩ',
      'image': R.drawable.img_step3,
      'text':
          'Nhận sự tư vấn, hỗ trợ trực tiếp từ đội ngũ bác sĩ và Chuyên gia giàu kinh nghiệm',
    }
  ];

  Timer? _timer;

  String version = '';
  String buildNumber = '';
  String sharedCode = '';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.resumed:
        if (_loginZaloProgress != _LoginZaloProgress.inprogress) break;
        final attempt = _zaloAttempt;
        Future.delayed(_zaloLostAfterResume, () {
          // Still waiting on the same attempt: its result got lost.
          if (!mounted ||
              _loginZaloProgress != _LoginZaloProgress.inprogress ||
              attempt != _zaloAttempt) {
            return;
          }
          _retry++;
          if (_retry == 1) {
            loginZalo(isRetry: true);
          } else {
            Message.showToastMessage(
                context, "zalo_second_failed_message".tr());
          }
        });
        break;
      default:
        break;
    }
  }

  @override
  void initState() {
    super.initState();
    Observable.instance.addObserver(this);
    WidgetsBinding.instance.addObserver(this);
    // DynamicLinkConfig.instance.getLongLink();
    // DynamicLinkConfig.instance.setUpHandleDeepLink();
    // if (widget.sharedCode != "") {
    //   Navigator.pushNamed(
    //     context,
    //     NavigatorName.register,
    //     arguments: widget.sharedCode,
    //   );
    // }

    //startTimer();
    DeepLinkConfig.setUpHandleDeepLink(onHaveLink: (code) {
      if (code?.isNotEmpty == true) {
        sharedCode = code ?? '';
        // Navigator.pushNamed(
        //   context,
        //   NavigatorName.register,
        //   arguments: code,
        // );
      }
    });
    //  getSecuredModel();
    //  getVersion();

    if (widget.sharedCode.isNotEmpty) {
      sharedCode = widget.sharedCode;
      // Navigator.pushNamed(
      //   context,
      //   NavigatorName.register,
      //   arguments: widget.sharedCode,
      // );
    }
    Future.delayed(Duration(milliseconds: 600), () async {
      print(
          '[ONBOARDING] native splash removed: ${DateTime.now().millisecondsSinceEpoch}');
      FlutterNativeSplash.remove();
      checkReferralCode();
    });
    firebaseSetup();
    _resumeZaloLoginLostWithProcess();
    if (BranchioLinkConfig.instance.hasPendingLoginDeeplink) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // This runs after the frame is built
        Navigator.of(context).pushNamed(NavigatorName.login, arguments: '');
        BranchioLinkConfig.instance.clearPendingLoginData();
      });
    }
  }

  Future firebaseSetup() async {
    await TrackingManager.analytics.logScreenView(
        screenName: "welcome", screenClass: "StepListController");
    AppSettings.currentScreenName = 'welcome';
  }

  @override
  void update(
      Observable observable, String? notifyName, Map<dynamic, dynamic>? map) {
    if (notifyName == Const.NAVIGATE_TO_PROFILE_TAB) {
      setState(() {});
    }
    if (notifyName == Const.NAVIGATE_TO_REGISTER) {
      Navigator.pushNamed(context, NavigatorName.register);
    }
  }

  void startTimer() {
    _timer = new Timer.periodic(Duration(seconds: 3), (Timer timer) {
      if (currentPage < 2) {
        currentPage += 1;
      } else {
        currentPage = 0;
      }
      pageController.animateToPage(currentPage,
          duration: Duration(milliseconds: 500), curve: Curves.easeIn);
    });
  }

  checkReferralCode() async {
    final String? referalCode = BranchioLinkConfig.instance.referalCode;
    if (referalCode != null) {
      print('[QR] checkReferralCode: $referalCode');
      // await Navigator.pushNamed(
      //   context,
      //   NavigatorName.register,
      //   arguments: {
      //     'referalCode': referalCode,
      //   },
      // );
    }
  }

  // getSecuredModel() async {
  //   try{
  //     secureModel = await UserClient().fetchInfoSecure();
  //     await AppSettings.saveEnvironment(secureModel?.environment);
  //     AppSettings.environment = secureModel?.environment;
  //     AppSettings.secureModel = secureModel;
  //     AppClient();
  //   } catch(exception){
  //     secureModel = SecureModel(
  //       email: "lienhe@diab.com.vn",
  //       support: "Supporter",
  //       hotline: "0768 07 07 27",
  //       security: "security",
  //       environment: "staging",
  //     );
  //     AppClient();
  //   }
  // }

  getVersion() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    version = packageInfo.version;
    buildNumber = packageInfo.buildNumber;
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    // DynamicLinkConfig.instance.dispose();
    Observable.instance.removeObserver(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: IntrinsicHeight(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: MediaQuery.of(context).size.height -
                    MediaQuery.of(context).padding.top -
                    MediaQuery.of(context).padding.bottom,
              ),
              child: Stack(
                children: [
                  Column(
                    // mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SpacingColumn(
                        spacing: 25.h,
                        children: [
                          SizedBox(height: 20.h),
                          SizedBox(
                            height: 290.h,
                            child: PageView.builder(
                                onPageChanged: (index) async {
                                  // final name = data[index]['name']!;
                                  // await TrackingManager.logEvent(
                                  //     name: 'component_clicked',
                                  //     parameters: {
                                  //       "screen_name": 'welcome',
                                  //       'object_index': index,
                                  //       'object_title': name,
                                  //       'component_name': 'slider_welcome',
                                  //     });
                                  setState(() {
                                    currentPage = index;
                                  });
                                },
                                controller: pageController,
                                itemCount: data.length,
                                itemBuilder: (BuildContext context, int index) {
                                  final name = data[index]['name']!;
                                  final image = data[index]['image']!;
                                  final text = data[index]['text']!;
                                  return imageItem(context, name, image, text);
                                }),
                          ),
                          SmoothPageIndicator(
                            controller: pageController,
                            count: 3,
                            effect: ExpandingDotsEffect(
                                dotWidth: 5,
                                dotHeight: 5,
                                dotColor: Color(0xFFD3D3D3),
                                activeDotColor: R.color.mainColor),
                          ),
                          builtItemText(
                            data[currentPage]['name']!,
                            data[currentPage]['text']!,
                          ),
                          SizedBox(height: 20),
                        ],
                      ),
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.only(left: 16, right: 16),
                            margin: EdgeInsets.only(bottom: 12),
                            child: SpacingColumn(
                                spacing: 14,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: () async {
                                      await TrackingManager.trackEvent(
                                        'login_select',
                                        'welcome',
                                        params: {'method': 'phone'},
                                      );
                                      Navigator.pushNamed(
                                        context,
                                        NavigatorName.login,
                                        arguments: sharedCode,
                                      );
                                    },
                                    child: Container(
                                      height: 52,
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 16),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            R.color.greenGradientTop,
                                            R.color.greenGradientBottom
                                          ],
                                        ),
                                        borderRadius:
                                            BorderRadius.circular(200),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          SvgPicture.asset(
                                            width: 28,
                                            height: 28,
                                            R.icons.ic_device,
                                            color: R.color.white,
                                          ),
                                          GapW(12),
                                          Flexible(
                                            // Bounded width so AutoSizeText can shrink at large font.
                                            child: AutoSizeText(
                                              R.string.login_with_phone.tr(),
                                              maxLines: 1,
                                              style: TextStyle(
                                                color: R.color.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Container(
                                    height: 52,
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 16),
                                    decoration: BoxDecoration(
                                      color: R.color.white,
                                      borderRadius: BorderRadius.circular(26),
                                      border: Border.all(
                                          color: const Color(0xFFE0E0E0),
                                          width: 1),
                                    ),
                                    child: GestureDetector(
                                        onTap: () async {
                                          await TrackingManager.trackEvent(
                                            'login_select',
                                            'welcome',
                                            params: {'method': 'zalo'},
                                          );
                                          loginZalo();
                                        },
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            SvgPicture.asset(
                                              width: 28,
                                              height: 28,
                                              R.icons.ic_zalo,
                                            ),
                                            GapW(12),
                                            Flexible(
                                              // Bounded width so AutoSizeText can shrink at large font.
                                              child: AutoSizeText(
                                                R.string.login_with_zalo.tr(),
                                                maxLines: 1,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: R.color.color0xff111515,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w400,
                                                ),
                                              ),
                                            )
                                          ],
                                        )),
                                  ),
                                ]),
                          ),
                          SocialLoginSection(),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 5,
                    right: 5,
                    child: ButtonLanguagePicker(screenName: 'welcome'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _loginSuccess(String loginFrom) async {
    await TrackingManager.trackEvent(
      'login',
      'login',
      params: {
        'method': loginFrom.toLowerCase(),
      },
    );
  }

  registerAccount(
    String? providerKey,
    String? externalToken,
    String provider,
    String userName,
    bool update, {
    ZaloLoginResult? zaloAccount,
  }) async {
    try {
      Navigator.pushReplacementNamed(context, NavigatorName.update_info,
          arguments: {
            'type': provider.toLowerCase(),
            'googleAccount': null,
            'appleAccount': null,
            'zaloAccount': zaloAccount,
          });
      BotToast.closeAllLoading();
    } catch (error) {
      BotToast.closeAllLoading();
      Message.showToastMessage(context, error.toString());
    }
  }

  /// The app can be killed while the user is in Zalo (low-memory devices,
  /// a long first-time consent). The result never reaches the new process
  /// and the user lands back on this screen as if nothing happened. Zalo has
  /// already authorised the app by then, so one re-login finishes the job.
  void _resumeZaloLoginLostWithProcess() {
    final startedAt = appPreference.getIntData(_zaloPendingKey);
    if (startedAt == null) return;
    appPreference.removeData(_zaloPendingKey);
    final age = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(startedAt));
    if (age.isNegative || age > _zaloPendingMaxAge) return;
    TrackingManager.trackEvent('login_zalo_resume_after_relaunch', 'welcome');
    // After the native splash is gone (removed at 600ms in initState).
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) loginZalo(fromRelaunch: true);
    });
  }

  /// [isRetry]: a second attempt within the current session (resume
  /// handler). [fromRelaunch]: resuming a login lost with the process; it
  /// doesn't mark itself pending, so a device that keeps killing the app
  /// can't loop.
  void loginZalo({bool isRetry = false, bool fromRelaunch = false}) async {
    if (!isRetry) {
      _zaloSession++;
      _zaloSessionHandled = false;
      _retry = 0;
    }
    final session = _zaloSession;
    final attempt = ++_zaloAttempt;
    // Another attempt of this session already got a token, or a new tap
    // started a new session.
    bool isStale() => session != _zaloSession || _zaloSessionHandled;

    ZaloLoginResult? account;
    try {
      _loginZaloProgress = _LoginZaloProgress.inprogress;
      if (!fromRelaunch) {
        await appPreference.setData(
            _zaloPendingKey, DateTime.now().millisecondsSinceEpoch);
      }
      try {
        account = await ZaloService().login();
      } catch (_) {
        // Only the latest attempt reports a failure: an older one failing
        // while a newer one is running says nothing to the user.
        if (isStale() || attempt != _zaloAttempt) return;
        rethrow;
      } finally {
        if (attempt == _zaloAttempt) appPreference.removeData(_zaloPendingKey);
      }
      if (isStale()) return;
      _zaloSessionHandled = true;
      await AppSettings.setZaloId(account.id);
      await AppSettings.setZaloExternalToken(account.accessToken);
      _loginZaloProgress = _LoginZaloProgress.gottoken;
      BotToast.showLoading();
      await LoginClient().login({
        "client_id": Const.CLIENT_ID,
        "client_secret": Const.CLIENT_SECRET,
        "grant_type": "external",
        "external_token": account.accessToken, // Ensure account is not null
        "provider": 'Zalo',
        "zalo_id": account.id
      });
      final user = await UserClient().fetchUser(skipNotifiUI: true);
      if (user == null) {
        registerAccount(
          account.id, // Ensure account is not null
          account.accessToken, // Ensure account is not null
          'Zalo',
          account.name,
          true,
          zaloAccount: account,
        );
      } else {
        await TrackingManager.trackEvent(
          'login',
          'welcome',
          params: {
            'method': 'zalo',
          },
        );
        _loginSuccess("Zalo");
        BotToast.closeAllLoading();
        LoginRouting().navigateToHome(context);
      }
    } on ZaloLoginBackException catch (_) {
      _loginZaloProgress = _LoginZaloProgress.none;
      BotToast.closeAllLoading();
    } on ZaloLoginException catch (e, s) {
      _loginZaloProgress = _LoginZaloProgress.none;
      TrackingManager.recordError(e, s);
      BotToast.closeAllLoading();
      Message.showToastMessage(context, "zalo_first_failed_message".tr());
    } catch (error) {
      if (error is Error && error.code == '5' && account != null) {
        // registerAccount(
        //   account.id, // Ensure account is not null
        //   account.accessToken, // Ensure account is not null
        //   'Zalo',
        //   account.name,
        //   false,
        //   zaloAccount: account,
        // );
        _showModalSyncAccount(context, account.id, account.accessToken, 'Zalo',
            account.name, false, account);
      } else if (error is PlatformException && error.code == 'network_error') {
        _loginZaloProgress = _LoginZaloProgress.none;
        BotToast.closeAllLoading();
        Message.showToastMessage(
          context,
          R.string.error_can_not_connect_to_server.tr(),
        );
      } else {
        // Without this a later, unrelated return to the app would still see
        // "in progress" and reopen Zalo by itself.
        _loginZaloProgress = _LoginZaloProgress.none;
        BotToast.closeAllLoading();
        Message.showToastMessage(context, error.toString());
      }
    }
  }

  void _showModalSyncAccount(
      BuildContext context,
      String accountId,
      String accessToken,
      String providerName,
      String accountName,
      bool isUpdate,
      ZaloLoginResult result) {
    BotToast.closeAllLoading();
    SyncAccountModal.show(
      context,
      onTapSync: () async {
        Navigator.pushNamed(context, NavigatorName.sync_screen);
        await TrackingManager.logEvent(
          name: 'zalo_select_sync',
          parameters: {
            "screen_name": widget.screenName,
            'cta_button_name': 'cta_zalo_sync_yes',
          },
        );
      },
      onTapCancel: () async {
        registerAccount(
          accountId, // Ensure account is not null
          accessToken, // Ensure account is not null
          providerName,
          accountName,
          isUpdate,
          zaloAccount: result,
        );
        await AppSettings.setIsFirstDownload(false);
        try {
          await TrackingManager.logEvent(
            name: 'zalo_select_sync',
            parameters: {
              "screen_name": widget.screenName,
              'cta_button_name': 'cta_zalo_sync_no',
            },
          );
        } catch (e) {
          print(e);
        }
      },
    );
  }

  Widget imageItem(
      BuildContext context, String name, String image, String text) {
    return Image.asset(image);
  }

  Widget builtItemText(String name, String text) {
    return Column(
      children: [
        Text(
          name,
          style: TextStyle(
              color: R.color.textDark,
              fontSize: 24,
              fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ).tr(),
        SizedBox(
          height: 20,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 16),
          child: Text(
            text,
            style: TextStyle(
              color: Color(0xFF75797E),
              fontSize: 16,
              fontWeight: FontWeight.w400,
            ),
            textAlign: TextAlign.center,
          ).tr(),
        ),
      ],
    );
  }

  void _showRetryPopup() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("zalo_first_failed_message".tr()),
        actions: [
          TextButton(
            onPressed: () {
              // close the dialog
              Navigator.pop(context);
            },
            child: Text("action_cancel".tr()),
          ),
          TextButton(
            onPressed: () {
              // close the dialog
              Navigator.pop(context);

              // retry login
              loginZalo();
            },
            child: Text(
              "action_try_again".tr(),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
