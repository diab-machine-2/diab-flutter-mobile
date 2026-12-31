import 'dart:developer';

import 'package:bot_toast/bot_toast.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:flutter_svg/svg.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/branchio_link_config.dart';
import 'package:medical/src/app_setting/firebase_remote_config.dart';
import 'package:medical/src/modal/base/referral_code_temp.dart';
import 'package:medical/src/modal/error/error_model.dart';
import 'package:medical/src/modal/user/user_model.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/smart_goal_list_reponse.dart';
import 'package:medical/src/model/response/user_info_response.dart';
import 'package:medical/src/repo/user/user_client.dart';
import 'package:medical/src/service/zoom_service.dart';
import 'package:medical/src/utils/app_storages.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigation_util.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/Bmi/widget/add_bmi.dart';
import 'package:medical/src/widget/base/base_state.dart';
import 'package:medical/src/widget/conversation/conversations.dart';
import 'package:medical/src/widget/force_update/force_update_gate.dart';
import 'package:medical/src/widget/helper/notification_manager.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:medical/src/widget/home/widget/home_support_functions.dart';
import 'package:medical/src/widget/phone_update/phone_update_bottom_sheet.dart';
import 'package:medical/src/widget/subscription/phone_validation_manager.dart';
import 'package:medical/src/widget/home/home_v2.dart';
import 'package:medical/src/widget/my_plan_screens/activity_tab/activity_tab/activity_tab.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/my_plan.dart';
import 'package:medical/src/widget/subscription/pages/subscription_page.dart';
import 'package:medical/src/widget/subscription/subscription_cubit.dart';
import 'package:medical/src/widget/survey_screens/introduce_survey/introduce_survey.dart';
// import 'package:medical/src/widget/question_answer/question_answer_page.dart';
import 'package:medical/src/widget/tabbar/tabbar_v2_data.dart';
import 'package:medical/src/widget/voucher/presentation/widgets/webview_store.dart';
import 'package:medical/curved_navigation_bar/curved_navigation_bar.dart';
import 'package:medical/src/widget/benefit/benefit_introduce_bundle_page.dart';
import 'package:medical/src/widgets/common_page.dart';
import 'package:medical/src/widgets/gap_widget.dart';
import 'package:medical/src/widget/tabbar/page_jumper.dart';
import 'package:medical/src/widget/tabbar/content_deeplink.dart';

// Lightweight global accessor for current tab index
class TabbarRouteState {
  static int currentIndex = 0;
}

bool isHomeTabActive() {
  return TabbarRouteState.currentIndex == TabBarType.home.index;
}

class TabbarController extends StatefulWidget {
  const TabbarController({
    this.sharedCode,
    this.isRedirectFromNotification = false,
  });
  final String? sharedCode;
  final bool isRedirectFromNotification;

  @override
  State<TabbarController> createState() => _TabbarControllerState();
}

class _TabbarControllerState extends State<TabbarController>
    with Observer, RouteAware {
  /// The instance that last allowed the soft update prompt. A new tabbar can
  /// be mounted before the old one is disposed (pushReplacement), so only the
  /// owner may switch the prompt back off.
  static _TabbarControllerState? _softPromptOwner;
  PageController? pageController;
  // BottomTabbar? _bottomTabbar;
  late List<Widget> tabs;
  bool isNavigateToStepList = false;
  // final _checker = AppVersionChecker();
  final GlobalKey<CurvedNavigationBarState> _bottomTabbarKey = GlobalKey();

  final SubscriptionCubit _subscriptionCubit =
      SubscriptionCubit(AppRepository());

  final List<TabBarType> _bottomTabs = [
    TabBarType.home,
    TabBarType.program,
    TabBarType.library,
    TabBarType.chat,
    // TabBarType.store,
  ];

  int _initialPage = 0;
  late int _lastIndex = _initialPage;
  late final PageJumper _pageJumper = PageJumper(
    pageController!,
    isMounted: () => mounted,
    onJumped: _onPageJumped,
  );
  bool _pendingPhoneValidation = false;

  @override
  void initState() {
    print('[ROUTE] TabbarController initState');
    initData();
    super.initState();
  }

  void initData() async {
    _trackUserVisit();
    tabs = [
      HomeController(sharedCode: widget.sharedCode),
      _buildProgramTab(),
      MyPlanPage(index: 0),
      Conversations(),
      // _buildStoreTab(),
    ];
    Observable.instance.addObserver(this);
    NotificationManager.instance.requestFirebaseToken(context);
    final String? activityId = BranchioLinkConfig.instance.activityId;
    final String? lessonId = BranchioLinkConfig.instance.lessonId;
    final String? meetingId = BranchioLinkConfig.instance.meetingId;

    if (activityId != null || meetingId != null) {
      _initialPage = TabBarType.program.index;
    } else if (lessonId != null || widget.isRedirectFromNotification) {
      _initialPage = TabBarType.library.index;
    }
    pageController = PageController(initialPage: _initialPage);

    // Store-version check moved to the app-wide ForceUpdateGate (app.dart).

    if (AppSettings.userInfo?.packageType == PackageType.free) {
      await _subscriptionCubit.getSubscriptionBanners();
    }

    Future.delayed(Duration(seconds: 1), () async {
      FlutterNativeSplash.remove();
    });
    _checkUserReferralCode();
    _checkExistZoomId();
    BranchioLinkConfig.instance.tryNavigateBooking(initial: true);

    print('[ROUTE] TabbarController initialization complete');

    // Deeplink navigation is handled by _checkPendingDeeplinks() below.
    // Do NOT fire observer notifications here as they would cause duplicate
    // navigation (observer in TabbarController + observer in ActivityTabPage).

    // Check if we have any pending deeplinks to navigate to
    _checkPendingDeeplinks();
    BranchioLinkConfig.instance.checkPendingMeasurementScreen();
    BranchioLinkConfig.instance.checkPendingMedicineTab();
  }

  // Check for pending deeplinks after initialization
  void _checkPendingDeeplinks() {
    if (BranchioLinkConfig.instance.hasPendingDeeplink) {
      print(
          "[ROUTE] TabbarController found pending deeplink, scheduling navigation");
      BranchioLinkConfig.instance.scheduleDeeplinkNavigation();
    } else {
      // Always check for pending content navigation (BCB campaign, lab result,
      // smart-goal, lesson, activity) which use their own pending flags
      // instead of the generic hasPendingDeeplink flag.
      // This handles the cold-start case where the deep link was received
      // before the app finished initializing.
      BranchioLinkConfig.instance.checkPendingContentNavigation();
    }
  }

  void _trackUserVisit() async {
    final clickedBranchLink = await AppSettings.getClickedBranchLink();
    print('[TRACKING] ${clickedBranchLink == true ? 'deeplink' : 'organic'}');
    TrackingManager.trackEvent(
      'home_app_open',
      'home',
      params: {
        'source': clickedBranchLink == true ? 'deeplink' : 'organic',
      },
    );
  }

  String getComponentName(int index) {
    return _bottomTabs.elementAt(index).title;
  }

  void _onBottomNavigationBarTap(int index) async {
    await TrackingManager.trackEvent(
      'home_select_tabbar',
      'home',
      params: {
        'component_name': getComponentName(index),
      },
    );
    if (index == TabBarType.store.index) {
      BotToast.showLoading();
      Future.delayed(Duration(seconds: 1), () async {
        TrackingManager.trackEvent(
          'component_clicked',
          'StoreInApp',
          params: {
            'cta_button_name': 'cta_btn_store',
          },
        );
      });
      _jumpTo(index);
    } else if (index == TabBarType.chat.index) {
      // _jumpTo(index);
      // _lastIndex = index;
      _onChatWithAI();
    } else if (index == -1) {
      // _showMaterialDialog();
    } else {
      _jumpTo(index);
      TabbarRouteState.currentIndex = index;

      // Check phone validation when switching to home tab
      if (index == TabBarType.home.index) {
        if (_pendingPhoneValidation) {
          // Ensure we are at the tabbar route before showing
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _checkPhoneValidationOnHomeTab();
          });
        }
      }
    }
  }

  void _onChatWithAI() {
    Navigator.pushNamed(context, NavigatorName.conversation_chatbot_ai);
  }

  /// Check phone validation when home tab becomes active
  Future<void> _checkPhoneValidationOnHomeTab() async {
    try {
      // Ensure this tabbar route is the top-most
      final route = ModalRoute.of(context);
      if (route == null || route.isCurrent != true) return;

      final isHomeRoute = route.settings.name == NavigatorName.tabbar;

      // Ensure we are at tabbar route and Home tab
      log('isHomeRoute: $isHomeRoute');
      log('isHomeTabActive: ${isHomeTabActive()}');
      if (!isHomeRoute) return;
      if (!isHomeTabActive()) return;

      // Check if we're actually on the app's root (not on a detail page)
      // by checking if there are any routes pushed on top of the tabbar
      // IMPORTANT: use rootNavigator to detect routes above the tabbar
      final rootNavigator = Navigator.of(context, rootNavigator: true);
      final canPop = rootNavigator.canPop();

      // Only show phone validation if we're truly on the home screen
      // (no routes pushed on top of tabbar)
      if (canPop) {
        log('Phone validation skipped - user is on detail page');
        return;
      }

      final shouldShow =
          await PhoneValidationManager.shouldShowAndResetPhoneValidation();

      if (shouldShow) {
        // Show phone update bottom sheet
        PhoneUpdateBottomSheet.show(context);
        _pendingPhoneValidation = false; // consume pending flag
      }
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }
  }

  void _checkExistZoomId() async {
    final String? meetingId = BranchioLinkConfig.instance.meetingId;
    if (meetingId != null) {
      await Future.delayed(Duration(seconds: 1));
      ZoomService().launchZoomMeeting(
          meetingId, BranchioLinkConfig.instance.meetingPassword!);
    }
  }

  /// Reloads the user, then rebuilds the tabs with it. If the request fails
  /// the current tabs stay as they are, the loading overlay is still closed
  /// and the error is recorded as non-fatal.
  Future<void> _reloadUserAndTabs(
      {bool skipNotifiUI = false, bool showLoading = false}) async {
    if (showLoading) BotToast.showLoading();
    try {
      await UserClient().fetchUser(skipNotifiUI: skipNotifiUI);
    } catch (e, s) {
      TrackingManager.recordError(e, s);
      return;
    } finally {
      if (showLoading) BotToast.closeAllLoading();
    }
    if (!mounted) return;
    setState(() {
      tabs = [
        HomeController(sharedCode: widget.sharedCode),
        _buildProgramTab(),
        MyPlanPage(index: 0),
        Conversations(),
        _buildStoreTab(),
      ];
    });
  }

  void _checkExistLessonId() async {
    // Peek (don't consume) the lessonId — this only decides which tab to
    // jump to. LessonTabPage is the one that actually pushes the lesson
    // detail route once it (re)builds on the Library tab, and it consumes
    // the id itself via removeLessonId() after navigating. Consuming it
    // here would race LessonTabPage's own observer callback and could
    // clear the id before LessonTabPage ever reads it.
    final links = BranchioLinkConfig.instance;
    await openContentDeeplink(
      lessonId: links.lessonId,
      hasActivity: links.activityId != null,
      consumeActivityId: links.consumeActivityId,
      releaseActivity: links.removeActivityId,
      showLibrary: () {
        _jumpTo(TabBarType.library.index);
        _bottomTabbarKey.currentState?.setPage(TabBarType.library.index);
      },
      showProgram: () {
        _jumpTo(TabBarType.program.index);
        _bottomTabbarKey.currentState?.setPage(TabBarType.program.index);
      },
      openActivity: (activityId) async {
        await Future.delayed(Duration(milliseconds: 500));
        if (!mounted) return;
        final navContext = navigatorKey.currentState?.context;
        if (navContext == null) {
          TrackingManager.recordError(
            StateError('No navigator to open activity deep link'),
            StackTrace.current,
          );
          return;
        }
        NavigationUtil.navigatePage(
          navContext,
          IntroduceSurveyPage(
              survey: SmartGoalList(surveyId: activityId, state: 0)),
        );
      },
    );
  }

  void _checkUserReferralCode() async {
    // Pre-builds the share link in the background. It needs the signed-in
    // user and throws when Branch fails; nothing here waits for it, so a
    // failure is recorded instead of escaping as an uncaught error. Share
    // screens then read a null shareLink, the same as when Branch failed
    // before.
    if (AppSettings.userInfo != null) {
      BranchioLinkConfig.instance
          .createShareReferralLink()
          .catchError((Object e, StackTrace s) {
        TrackingManager.recordError(e, s);
      });
    }
    ReferralCodeTemp? referralCodeData = await AppStorages.getReferralCode();
    if (referralCodeData != null) {
      AppStorages.removeReferralCode();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) routeObserver.subscribe(this, route);
  }

  // The soft "update recommended" prompt (ForceUpdateGate) may only show
  // while this screen is the visible route — never over a pushed page.
  @override
  void didPush() => _syncSoftUpdatePrompt();

  @override
  void didPopNext() => _syncSoftUpdatePrompt();

  @override
  void didPushNext() => _setSoftUpdatePrompt(false);

  void _syncSoftUpdatePrompt() {
    if (!mounted) return;
    _setSoftUpdatePrompt(ModalRoute.of(context)?.isCurrent ?? false);
  }

  void _setSoftUpdatePrompt(bool allowed) {
    if (allowed) {
      _softPromptOwner = this;
    } else if (_softPromptOwner == this) {
      _softPromptOwner = null;
    }
    // Called during build/dispose; the gate is an ancestor, so notify it
    // after the frame with the final owner state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ForceUpdateGate.softPromptAllowed.value = _softPromptOwner != null;
    });
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _setSoftUpdatePrompt(false);
    Observable.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<void> update(Observable observable, String? notifyName,
      Map<dynamic, dynamic>? map) async {
    if (notifyName == 'unauthorized') {
      await TrackingManager.logEvent(
        name: 'login_session_end',
        parameters: {
          "screen_name": AppSettings.currentScreenName,
          'error_message':
              R.string.phien_dang_nhap_het_han_vui_long_dang_nhap_lai.tr(),
        },
      );
      if (!isNavigateToStepList) {
        Message.showToastMessage(context,
            R.string.phien_dang_nhap_het_han_vui_long_dang_nhap_lai.tr());
        AppSettings.logout();
        isNavigateToStepList = true;
      }
    }
    if (notifyName == Const.NAVIGATE_TO_MY_PLAN_TAB) {
      int position = 0;
      if (map != null) {
        position = map['position'] ?? 0;
      }
      NavigationUtil.popToFirst(context);
      if (position == 0) {
        _jumpTo(TabBarType.program.index);
        _bottomTabbarKey.currentState?.setPage(TabBarType.program.index);
      } else {
        _jumpTo(TabBarType.library.index);
        _bottomTabbarKey.currentState?.setPage(TabBarType.library.index);
        await Future.delayed(
          const Duration(milliseconds: 10),
        );

        if (position == 1) {
          Observable.instance
              .notifyObservers([], notifyName: Const.NAVIGATE_TO_LESSON_TAB);
        } else if (position == 2) {
          Observable.instance
              .notifyObservers([], notifyName: Const.NAVIGATE_TO_EXERCISE_TAB);
        }
      }
    }
    if (notifyName == Const.NAVIGATE_TO_PROFILE_TAB) {
      _jumpTo(TabBarType.home.index);
    }
    if (notifyName == Const.NAVIGATE_HOME_TAB && !isHomeTabActive()) {
      _jumpTo(TabBarType.home.index);
      _bottomTabbarKey.currentState?.setPage(TabBarType.home.index);
    }
    if (notifyName == Const.NAVIGATE_TO_CHAT_TAB) {
      Navigator.of(context).popUntil((route) =>
          route.isFirst || route.settings.name == NavigatorName.tabbar);
      _onChatWithAI();
    }
    if (notifyName == Const.NAVIGATE_TO_LESSON_DETAIL ||
        notifyName == Const.NAVIGATE_TO_ACTIVITY_DETAIL) {
      _checkExistLessonId();
    }
    if (notifyName == Const.NAVIGATE_TO_LESSON_TAB) {
      final targetIndex = TabBarType.library.index;
      // Keep PageView and CurvedNavigationBar in sync (same as _checkExistLessonId).
      // A delayed setPage alone could leave the body on Library while the bar still showed Program.
      _jumpTo(targetIndex);
      _bottomTabbarKey.currentState?.setPage(targetIndex);
    }
    if (notifyName == Const.UPDATE_SUBSCRIPTION) {
      await _reloadUserAndTabs(showLoading: true);
      if (!mounted) return;

      NavigationUtil.popToFirst(context);

      _jumpTo(TabBarType.program.index);
      _bottomTabbarKey.currentState?.setPage(TabBarType.program.index);

      // _jumpTo(TabBarType.home.index);
      // _bottomTabbarKey.currentState?.setPage(TabBarType.home.index);
    }

    if (notifyName == Const.UPDATE_HAS_BUNDLE) {
      // Deferred to a post-frame callback: this notification can arrive
      // while a build is already in progress (e.g. AppSettings.hasBundle
      // flips again inside _buildProgramTab -> checkHasBundle below), and
      // calling setState on this ancestor mid-build throws.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            tabs = [
              HomeController(sharedCode: widget.sharedCode),
              _buildProgramTab(),
              MyPlanPage(index: 0),
              Conversations(),
              _buildStoreTab(),
            ];
          });
        }
      });
    }

    if (notifyName == Const.UPDATE_SUBSCRIPTION_WITHOUT_NAVIGATE_PROGRAM) {
      NavigationUtil.popToFirst(context);

      // skipNotifiUI: this handler already rebuilds `tabs` (including a
      // fresh HomeController) below to reflect the updated user info: letting
      // fetchUser() also broadcast "user_info_change" makes Home's own
      // listener (_HomeControllerState.update()) re-dispatch FetchHome() a
      // second time. This notifyName is only ever fired from
      // home_v2.dart's _pullToRefresh() and calendar_page.dart — neither
      // needs the broader broadcast on top of the tabs rebuild here.
      await _reloadUserAndTabs(skipNotifiUI: true);
    }

    if (notifyName == 'subscription_back_to_home') {
      await _reloadUserAndTabs(showLoading: true);
      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
        NavigatorName.tabbar,
        (route) => false, // This removes all routes from stack
      );
    }

    if (notifyName == Const.LANGUAGE_CHANGED) {
      setState(() {
        tabs = [
          HomeController(sharedCode: widget.sharedCode),
          _buildProgramTab(),
          MyPlanPage(index: 0),
          Conversations(),
          // _buildStoreTab(),
        ];
      });
    }

    if (notifyName == Const.NAVIGATE_TO_MY_PLAN_TAB_AUTO_TRIGGER_SUBSCRIPTION) {
      _jumpTo(TabBarType.program.index);
      _bottomTabbarKey.currentState?.setPage(TabBarType.program.index);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Observable.instance
            .notifyObservers([], notifyName: 'auto_trigger_paywall');
      });
    }
  }

  void _jumpTo(int index) async {
    if (_lastIndex != TabBarType.home.index && index == TabBarType.home.index) {
      Observable.instance.notifyObservers([], notifyName: "back_to_home");
      // Check phone validation when programmatically navigating to home tab
      final shouldShow =
          await PhoneValidationManager.shouldShowPhoneValidation();
      if (!mounted) return;
      if (index == TabBarType.home.index && shouldShow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _checkPhoneValidationOnHomeTab();
        });
      }
    }
    _lastIndex = index;
    _pageJumper.jumpTo(index);
  }

  void _onPageJumped(int index, {required bool deferred}) {
    TabbarRouteState.currentIndex = index;
    // A jump requested before the first frame (deep link, notification)
    // came while the bottom bar was not built, so the caller's
    // `_bottomTabbarKey.currentState?.setPage(...)` did nothing. Move the bar
    // through its index (didUpdateWidget) rather than setPage, which would
    // fire onTap again.
    if (deferred && index != _initialPage) {
      setState(() => _initialPage = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: const Color(0xFFE8F3F3),
      body: PageView(
        physics: const NeverScrollableScrollPhysics(),
        controller: pageController,
        children: tabs,
      ),
      bottomNavigationBar: CurvedNavigationBar(
        key: _bottomTabbarKey,
        index: _initialPage,
        backgroundColor: Colors.transparent,
        color: Colors.white,
        buttonBackgroundColor: const Color(0xFF008479),
        // #666666 (was #9C9C9C, contrast ~2.7:1 on white): readable
        // inactive tab icons and titles, ~5.7:1.
        normalButtonColor: R.color.primaryGreyColor,
        activeButtonColor: Colors.white,
        activeButtonBorderColor: const Color(0xFFE1FAF8),
        height: 56.0,
        assetPaths: _bottomTabs.map((e) => e.iconPath).toList(),
        tabTitles: _bottomTabs.map((e) => e.title).toList(),
        activeIconReplacement: (path) {
          return path.replaceAll(".png", "_active.png");
        },
        onTap: _onBottomNavigationBarTap,
      ),
    );
  }

  Widget _buildProgramTab() {
    final bool hasBundle = AppSettings.checkHasBundle();
    // log('[ACTIVE] userPackageType: ${jsonEncode(AppSettings.userInfo)}');
    print('[ACTIVE] userPackageType: ${AppSettings.userInfo?.packageType}');
    print('[ACTIVE] ownPackage: ${AppSettings.userInfo?.ownPackage}');
    print('[ACTIVE] isOwnPackage: ${AppSettings.isOwnPackage}');
    print('[ACTIVE] hasBundle: $hasBundle');
    if (AppSettings.userInfo?.packageType == PackageType.free) {
      if (hasBundle == true) {
        return const BenefitIntroduceBundlePage(hideBackButton: true);
      }
      return MultiBlocProvider(
        providers: [
          BlocProvider<MyPlanCubit>(
            create: (context) => MyPlanCubit(AppRepository(), 0),
          ),
          BlocProvider<SubscriptionCubit>.value(
            value: _subscriptionCubit,
          ),
        ],
        child: SubscriptionPage(),
      );
    } else {
      return BlocProvider(
        create: (context) => MyPlanCubit(AppRepository(), 0),
        child: BlocBuilder<MyPlanCubit, MyPlanState>(
          builder: (context, state) {
            return CommonPage(
              title: R.string.program.tr(),
              // background: R.drawable.bg_welcome,
              backgroundColor: R.color.backgroundColorNew,
              appbarColor: R.color.greenGradientBottom,
              textColor: R.color.white,
              hideAllBackButton: true,
              appBarAction: AppSettings.hasBundle == true
                  ? Container(
                      height: double.infinity,
                      margin: EdgeInsets.fromLTRB(0, 12, 16, 12),
                      decoration: ShapeDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(1.00, 0.00),
                          end: Alignment(0.00, 1.00),
                          colors: [
                            const Color(0xFF3CB38D),
                            const Color(0xFF01635A),
                          ],
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        shadows: const [
                          BoxShadow(
                            color: Color(0x3F000000),
                            blurRadius: 5,
                            offset: Offset(0, 0),
                            spreadRadius: 0,
                          ),
                        ],
                      ),
                      child: InkWell(
                        onTap: () {
                          Navigator.pushNamed(
                              context, NavigatorName.benefit_introduce_bundle);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          clipBehavior: Clip.antiAlias,
                          decoration: ShapeDecoration(
                            shape: RoundedRectangleBorder(
                              side: BorderSide(
                                width: 1,
                                color: const Color(0xFFE5B542),
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.star,
                                color: Colors.white,
                                size: 18,
                              ),
                              GapW(4),
                              MediaQuery(
                                data: MediaQuery.of(context).copyWith(
                                  textScaler: MediaQuery.of(context)
                                      .textScaler
                                      .clamp(
                                          minScaleFactor: 1.0,
                                          maxScaleFactor: 1.3),
                                ),
                                child: Text(
                                  R.string.benefit_title.tr(),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontFamily: 'sfpro',
                                    fontWeight: FontWeight.w700,
                                    height: 1.50,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : InkWell(
                      onTap: () async {
                        HomeSupportFunctions.showModalAddData(context);
                      },
                      child: Container(
                        height: 36,
                        padding:
                            EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        margin: EdgeInsets.fromLTRB(0, 12, 16, 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: R.color.color0xffCAFAF5,
                          border: Border.all(
                            color: R.color.color0xff8FEBE0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SvgPicture.asset(
                              R.icons.ic_telephone,
                              width: 16,
                              height: 16,
                              color: R.color.greenGradientBottom,
                              fit: BoxFit.scaleDown,
                            ),
                            GapW(8),
                            MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                textScaler: MediaQuery.of(context)
                                    .textScaler
                                    .clamp(
                                        minScaleFactor: 1.0,
                                        maxScaleFactor: 1.3),
                              ),
                              child: Text(
                                R.string.contact.tr(),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontFamily: 'sfpro',
                                  fontWeight: FontWeight.w700,
                                  color: R.color.greenGradientBottom,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              child: ActivityTabPage(extendTabbar: true),
            );
          },
        ),
      );
    }
  }

  Widget _buildStoreTab() {
    if (FirebaseRemoteSetting.instance.storeNavigationUrl.isNotEmpty) {
      return WebviewStore(
          urlStore: FirebaseRemoteSetting.instance.storeNavigationUrl,
          rootPage: true);
    } else {
      return SizedBox();
    }
  }

}

void showPopupWeight({String? nextRoute, dynamic args, bool? hasExerciseData}) {
  showDialog(
    barrierColor: R.color.color0xff003F38.withOpacity(0.5),
    context: navigatorKey.currentContext!,
    builder: (_) => CustomNumPicker(
        callback: (number) async {
          try {
            BotToast.showLoading();
            UserModel userInfo = AppSettings.userInfo!;
            userInfo = userInfo.copyWith(weight: number?.toDouble());
            await UserClient()
                .updateUserInfo(AppSettings.userInfo!.id, userInfo);
            await UserClient().fetchUser();

            if (hasExerciseData != null && hasExerciseData) {
              Navigator.pushNamed(navigatorKey.currentContext!,
                  NavigatorName.exercrise_dashboard);
            } else {
              Navigator.pushNamed(navigatorKey.currentContext!,
                  nextRoute ?? NavigatorName.exercrise_add_v2,
                  arguments: args ?? {'type': 'input'});
            }
            BotToast.closeAllLoading();
          } catch (e, _) {
            BotToast.closeAllLoading();
            if (e is Error) {
              Message.showToastMessage(navigatorKey.currentContext!, e.message);
            } else {
              Message.showToastMessage(
                  navigatorKey.currentContext!, e.toString());
            }
          }
        },
        title: R.string.update_weight.tr(),
        subTitle: R.string.update_weight_description.tr(),
        max: 200,
        numberDefault: 50,
        unit: R.string.kg.tr()),
  );
}
