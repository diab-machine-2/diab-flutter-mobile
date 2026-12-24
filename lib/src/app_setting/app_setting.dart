import 'dart:convert';

import 'package:flutter_branch_sdk/flutter_branch_sdk.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:medical/src/app.dart';
import 'package:medical/src/modal/home/home_model.dart';
import 'package:medical/src/modal/user/category_user_model.dart';
import 'package:medical/src/modal/user/user_model.dart';
import 'package:medical/src/model/preference/app_preference.dart';
import 'package:medical/src/model/response/smart_goal_list_reponse.dart';
import 'package:medical/src/repo/login/login_client.dart';
import 'package:medical/src/utils/app_log.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/calendar/calendar_booking_cubit.dart';
import 'package:medical/src/widget/helper/http_helper.dart';
import 'package:medical/src/widget/home/fliter_enum.dart';
import '../modal/user/secure.dart';

class AppSettings {
  static UserModel? userInfo;
  static bool isGetUser = false;
  static double targetDuration = 0.0;
  static double targetBurnedCalorie = 0.0;
  static double weightGoal = 0.0;
  static List<SmartGoalList?> smartGoalDayList = [];
  static CategoryUserModel? categoryUserModel;
  static int? currentDateTime;
  static String environment = "";
  static SecureModel? secureModel;
  static bool isDisplayedWelcome = false;
  static String currentScreenName = '';
  static String? version;
  static String? buildNumber;
  static String? zaloId;
  static String zaloExternalToken = "";

  static bool showed50Message = false;
  static bool showed90Message = false;

  static bool isReloadCurrentUserInfo = false;

  static bool isOwnPackage = false;
  static bool _hasBundle = false;
  static bool get hasBundle => _hasBundle;
  static set hasBundle(bool value) {
    if (_hasBundle != value) {
      _hasBundle = value;
      Observable.instance.notifyObservers([], notifyName: Const.UPDATE_HAS_BUNDLE);
    }
  }

  /// True once a successful /App/Home response has set [hasBundle] this
  /// session. From then on the on-disk `home_data` cache is only a
  /// first-paint hint and must never override it — otherwise a bundle
  /// deleted server-side keeps getting resurrected from the stale cache
  /// (see [checkHasBundle]), flip-flopping hasBundle true/false on every
  /// TabbarController rebuild. Reset on [deleteHomeData] (logout).
  static bool _hasBundleFromServer = false;

  /// Authoritative value from a fresh /App/Home response. Also patches the
  /// cached `home_data` right away so the next cold start's first paint
  /// doesn't show the stale value, even if the rest of the home fetch (which
  /// rewrites the full cache later) never completes.
  static void setHasBundleFromServer(bool value) {
    _hasBundleFromServer = true;
    hasBundle = value;
    final cached = appPreference.getData('home_data') ?? '';
    if (cached.isEmpty) return;
    try {
      final jsonData = json.decode(cached);
      if (jsonData is Map<String, dynamic> && jsonData['hasBundle'] != value) {
        jsonData['hasBundle'] = value;
        appPreference.setData('home_data', jsonEncode(jsonData));
      }
    } catch (_) {}
  }

  /// Value read from the on-disk cache — ignored once the server has
  /// answered this session.
  static void setHasBundleFromCache(bool value) {
    if (_hasBundleFromServer) return;
    hasBundle = value;
  }

  static bool isFirstDownload = true;

  static bool isSyncSuccess = false;

  static String _countryCode = "VN";
  static bool get isUS => _countryCode == "US";
  static String get countryCode => _countryCode;
  static void setCountryCode(String code) {
    _countryCode = code;
  }

  static bool get isRegionAllowInputDevice =>
      Const.REGION_ALLOW_CONNECT_DEVICE.contains(countryCode);

  static bool _splashScreenInitDone = false;
  static bool get splashScreenInitDone => _splashScreenInitDone;
  static void setSplashScreenInitDone(bool value) {
    _splashScreenInitDone = value;
  }

  static Future<void> setZaloId(String id) async {
    zaloId = id;
    appPreference.setData("zaloId", id);
  }

  static Future<String?> getZaloId() async {
    return appPreference.getData("zaloId");
  }

  static Future<void> setZaloExternalToken(String id) async {
    zaloExternalToken = id;
    appPreference.setData("zaloExternalToken", id);
  }

  static Future<String?> getZaloExternalToken() async {
    return appPreference.getData("zaloExternalToken");
  }

  static Future<void> clearZaloId() async {
    appPreference.removeData("zaloId");
    appPreference.removeData("zaloExternalToken");
  }

  static Future<void> setIsFirstDownload(bool value) async {
    isFirstDownload = value;
    appPreference.setData("isFirstDownload", value);
  }

  static Future<bool> getIsFirstDownload() async {
    bool result =
        appPreference.getBoolData("isFirstDownload", defaultValue: true);
    return result;
  }

  static Future<bool> setValueOfClickShortGuideIndex(
      int screenIndex, int value) async {
    List<int> valueOfClickShortGuideList = await getValueOfClickShortGuide();
    valueOfClickShortGuideList[screenIndex] = value;
    String valueOfClickShortGuide = valueOfClickShortGuideList.join(' ');
    appPreference.setData("valueOfClickShortGuide", valueOfClickShortGuide);
    return true;
  }

  static Future<List<int>> getValueOfClickShortGuide() async {
    String valueString = appPreference.getData("valueOfClickShortGuide") ??
        "0 0 0 0 0 0 0"; // length always is 7
    List<int> valueList =
        valueString.split(' ').map((string) => int.parse(string)).toList();
    return valueList;
  }

  static Future<bool> setIsRetryFetchFirebaseRemoteConfig(
      bool isRetryFetchFirebaseRemoteConfig) async {
    appPreference.setData(
        "isRetryFetchFirebaseRemoteConfig", isRetryFetchFirebaseRemoteConfig);
    return isRetryFetchFirebaseRemoteConfig;
  }

  static Future<bool> getIsRetryFetchFirebaseRemoteConfig() async {
    return appPreference.getBoolData("isRetryFetchFirebaseRemoteConfig");
  }

  static Future<String> setFirebaseRemoteSettings(String settings) async {
    appPreference.setData("firebaseRemoteSettings", settings);
    return settings;
  }

  static Future<String> getFirebaseRemoteSettings() async {
    return appPreference.getData("firebaseRemoteSettings") ?? "";
  }

  static Future<bool> setIsSyncing(bool isSyncing) async {
    appPreference.setData("isSyncing", isSyncing);
    return isSyncing;
  }

  static Future<bool> getIsSyncing() async {
    return appPreference.getBoolData("isSyncing");
  }

  static Future<bool> setIsRemainStep(bool isRemainStep) async {
    appPreference.setData("isRemainStep", isRemainStep);
    return isRemainStep;
  }

  static Future<bool> getIsRemainStep() async {
    return appPreference.getBoolData("isRemainStep");
  }

  static Future<String> setLatestTimeStep(String latestTimeStep) async {
    appPreference.setData("latestTimeStep", latestTimeStep);
    return latestTimeStep;
  }

  static Future<String?> getLatestTimeStep() async {
    return appPreference.getData("latestTimeStep");
  }

  static Future<void> clearStepStatus() async {
    appPreference.removeData("isRemainStep");
    appPreference.removeData("latestTimeStep");
  }

  static Future<void> syncDataFromHealthApp() async {
    var isSyncing = await AppSettings.getIsSyncing();
    print("isSyncing======>" + isSyncing.toString());
    if (!isSyncing)
      await Observable.instance
          .notifyObservers([], notifyName: "syncing_heath_app");
  }

  static Future<bool> clearIsSyncing() async {
    appPreference.removeData("isSyncing");
    return true;
  }

  static Future<bool> saveEnvironment(String? env) async {
    appPreference.setData(Const.ENVIRONMENT, env);
    return true;
  }

  static Future<String> getEnvironment() async {
    final env = appPreference.getData(Const.ENVIRONMENT) ?? '';
    return env;
  }

  static Future<bool> clearEnvironment() async {
    appPreference.removeData(Const.ENVIRONMENT);
    return true;
  }

  static Future<bool> saveToken(String? token) async {
    Console.log("saveToken", token);
    appPreference.setData(Const.TOKEN, token);
    return true;
  }

  static Future<String> getToken() async {
    final token = appPreference.getData(Const.TOKEN) ?? '';
    Console.log("getToken", token);
    return token;
  }

  static Future<String> getDocosanToken() async {
    final token = appPreference.getData(Const.DOCOSAN_TOKEN) ?? '';
    Console.log("getDocosanToken", token);
    return token;
  }

  static Future<bool> saveDocosanToken(String? token) async {
    Console.log("saveDocosanToken", token);
    appPreference.setData(Const.DOCOSAN_TOKEN, token);
    return true;
  }

  static Future<String> getOrganizationApiKey() async {
    final apiKey = appPreference.getData(Const.ORGANIZATION_API_KEY) ?? '';
    Console.log("getOrganizationApiKey", apiKey);
    return apiKey;
  }

  static Future<bool> saveOrganizationApiKey(String? apiKey) async {
    Console.log("saveOrganizationApiKey", apiKey);
    appPreference.setData(Const.ORGANIZATION_API_KEY, apiKey);
    return true;
  }

  static Future<bool> clearOrganizationApiKey() async {
    appPreference.removeData(Const.ORGANIZATION_API_KEY);
    return true;
  }

  static Future<bool> saveClickedBranchLink(bool? clickedBranchLink) async {
    Console.log("saveClickedBranchLink", clickedBranchLink);
    appPreference.setData(
        Const.CLICKED_BRANCH_LINK, clickedBranchLink.toString());
    return true;
  }

  static Future<bool> getClickedBranchLink() async {
    final clickedBranchLink =
        appPreference.getData(Const.CLICKED_BRANCH_LINK) ?? '';
    Console.log("getClickedBranchLink", clickedBranchLink);
    return clickedBranchLink == 'true';
  }

  /// Persists the identifier of the last Branch deep link click that was
  /// fully processed, on disk (survives app restarts and logout/login).
  ///
  /// Branch's `getFirstReferringParams()`/`getLatestReferringParams()` keep
  /// returning the same click data for the lifetime of the install (or until
  /// a new link is clicked) — without this persisted guard, every cold app
  /// start would re-run the deep link's navigation, since the in-memory
  /// dedup in `BranchioLinkConfig` resets with the process.
  static Future<void> saveLastProcessedBranchClick(String key) async {
    await appPreference.setData(Const.LAST_PROCESSED_BRANCH_CLICK, key);
  }

  static String getLastProcessedBranchClick() {
    return appPreference.getData(Const.LAST_PROCESSED_BRANCH_CLICK) ?? '';
  }

  /// `getFirstReferringParams()` returns the exact same install-attribution
  /// payload for the entire lifetime of the install, regardless of later
  /// clicks — so it must only ever be acted on once, ever. This flag (unlike
  /// [saveLastProcessedBranchClick]) doesn't compare payload content; it's a
  /// permanent "already looked at this API" marker.
  static Future<void> saveHasCheckedFirstReferringParams(bool value) async {
    await appPreference.setData(
        Const.HAS_CHECKED_FIRST_REFERRING_PARAMS, value.toString());
  }

  static bool getHasCheckedFirstReferringParams() {
    return appPreference.getData(Const.HAS_CHECKED_FIRST_REFERRING_PARAMS) ==
        'true';
  }

  static HomeModel? _precachedHome;
  static Future<void> loadPrecachedHome() async {
    _precachedHome = await getHome();
  }

  static HomeModel? popPrecachedHome() {
    final home = _precachedHome;
    _precachedHome = null;
    return home;
  }

  static Future<List<String>> getHomeFilters() async {
    // One label per ScreenList entry, in the current language. Stored labels
    // are translated text, so a list saved in another language (or a short
    // or unknown one) is mapped back through its period index; anything
    // unrecognised falls back to the screen's default period.
    final stored = appPreference.getStringList("homeFilters");
    return [
      for (final screen in ScreenList.values)
        periodLabelOf(
          screen,
          periodIndexOf(stored?.elementAtOrNull(screen.index),
              fallback: defaultPeriodIndex(screen)),
        ),
    ];
  }

  static Future<bool> setHomeFilters(int screenIndex, String value) async {
    List<String> filterList = await getHomeFilters();
    filterList[screenIndex] = value;
    appPreference.setData("homeFilters", filterList);
    return true;
  }

  static Future<bool> clearToken() async {
    appPreference.removeData(Const.TOKEN);
    appPreference.removeData(Const.DOCOSAN_TOKEN);
    appPreference.removeData('healthAppPermission');
    appPreference.removeData('position');
    return true;
  }

  static Future<bool> saveRefreshToken(String? token) async {
    appPreference.setData(Const.REFRESH_TOKEN, token);
    return true;
  }

  static Future<String> getRefreshToken() async {
    final token = appPreference.getData(Const.REFRESH_TOKEN) ?? '';
    return token;
  }

  static Future<bool> clearRefreshToken() async {
    appPreference.removeData(Const.REFRESH_TOKEN);
    return true;
  }

  static Future<bool> saveTokenLifeTime(int time) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    appPreference.setData('token_life_time', now + time);
    return true;
  }

  static Future<int> getTokenLifeTime() async {
    final time = appPreference.getIntData('token_life_time') ?? 0;
    return time;
  }

  static Future<bool> clearTokenLifeTime() async {
    appPreference.removeData('token_life_time');
    return true;
  }

  static Future<bool> saveHome(Map<String, dynamic>? data) async {
    final jsonString = jsonEncode(data);
    appPreference.setData('home_data', jsonString);
    if (data != null && data['hasBundle'] != null) {
      // Every caller passes a fresh /App/Home response.
      _hasBundleFromServer = true;
      hasBundle = data['hasBundle'] == true;
    }
    return true;
  }

  static Future<HomeModel?> getHome() async {
    final userData = appPreference.getData('home_data') ?? '';
    if (userData.isEmpty) {
      return null;
    }
    final jsonData = json.decode(userData);
    final data = HomeModel.fromJson(jsonData);
    setHasBundleFromCache(data.hasBundle);
    return data;
  }

  static bool checkHasBundle() {
    // Disk fallback only covers the window before anything has loaded; once
    // the server has answered, re-reading a stale `hasBundle: true` from disk
    // would resurrect a deleted bundle.
    if (hasBundle || _hasBundleFromServer) return hasBundle;
    final userData = appPreference.getData('home_data') ?? '';
    if (userData.isNotEmpty) {
      try {
        final jsonData = json.decode(userData);
        if (jsonData is Map<String, dynamic> && jsonData['hasBundle'] == true) {
          hasBundle = true;
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  static Future<bool> deleteHomeData() async {
    appPreference.removeData('home_data');
    _hasBundleFromServer = false;
    hasBundle = false;
    return true;
  }

  static Future<bool> saveSettings(dynamic setting) async {
    final jsonString = jsonEncode(setting);
    appPreference.setData('setting', jsonString);
    return true;
  }

  static Future<dynamic> getSettings() async {
    final settingData = appPreference.getData('setting') ?? '';
    final jsonData = json.decode(settingData);
    return jsonData;
  }

  static Future<bool> checkToken() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final tokenLifetime = await getTokenLifeTime();
    if (tokenLifetime > now) {
      return true;
    } else {
      Observable.instance.notifyObservers([], notifyName: "token_time_out");
      // DartNotificationCenter.post(channel: 'token_time_out');
      await logout();
      return false;
    }
  }

  static Future<bool> saveNiproDevices(
      List<Map<String, String>>? devices) async {
    final jsonString = jsonEncode(devices);
    appPreference.setData(Const.NIPRO_DEVICES, jsonString);
    return true;
  }

  static List<Map<String, String>> getNiproDevices() {
    final data = appPreference.getData(Const.NIPRO_DEVICES) ?? '';
    if (data.isEmpty) {
      return [];
    }
    final listData = json.decode(data) as List;
    return listData.map((e) => Map<String, String>.from(e)).toList();
  }

  static Future<String> getPeriodByScreen(int indexOfScreen) async {
    List<String> flilters = await AppSettings.getHomeFilters();
    int preriod = periodIndexOf(flilters.elementAtOrNull(indexOfScreen),
        fallback: defaultPeriodIndex(ScreenList.values[indexOfScreen]));
    return (preriod + 1).toString();
  }

  static Future<int> numberOfOpenHome() async {
    int? numberOfOpenHome = appPreference.getIntData("numberOfOpenHome");
    if (numberOfOpenHome == null) {
      numberOfOpenHome = 0;
    }
    return numberOfOpenHome;
  }

  static Future<int> increaseNumberOfOpenHome() async {
    int numberOfOpenHome = await AppSettings.numberOfOpenHome();
    numberOfOpenHome++;
    appPreference.setData("numberOfOpenHome", numberOfOpenHome);
    return numberOfOpenHome;
  }

  // Check to show 1st page -> Glucose
  static Future<String?> getLastOpenedGlucoseInputType() async {
    String? lastOpenedGlucoseInputType =
        appPreference.getData("lastOpenedGlucoseInputType");
    return lastOpenedGlucoseInputType;
  }

  static void setLastOpenedGlucoseInputType(String inputType) {
    appPreference.setData("lastOpenedGlucoseInputType", inputType);
  }

  static void clearLastOpenedGlucoseInputType() {
    appPreference.removeData("lastOpenedGlucoseInputType");
  }

  // Store exercise input method
  static Future<String?> getLastOpenedExerciseInputType() async {
    String? lastOpenedExerciseInputType =
        appPreference.getData("lastOpenedExerciseInputType");
    return lastOpenedExerciseInputType;
  }

  static void setLastOpenedExerciseInputType(String inputType) {
    appPreference.setData("lastOpenedExerciseInputType", inputType);
  }

  static void clearLastOpenedExerciseInputType() {
    appPreference.removeData("lastOpenedExerciseInputType");
  }

  static Future<void> saveZaloGroup(String? zaloGroup) async {
    if (zaloGroup != null && zaloGroup.isNotEmpty) {
      print('[ONBOARDING] saveZaloGroup: $zaloGroup');
      appPreference.setData("zaloGroup", zaloGroup);
    }
  }

  static Future<String?> getZaloGroup() async {
    return appPreference.getData("zaloGroup");
  }

  static Future<void> clearZaloGroup() async {
    appPreference.removeData("zaloGroup");
  }

  // Check to show 1st page -> Blood Pressure
  static Future<String?> getLastOpenedBloodPressureInputType() async {
    String? lastOpenedBloodPressureInputType =
        appPreference.getData("lastOpenedBloodPressureInputType");
    return lastOpenedBloodPressureInputType;
  }

  static void setLastOpenedBloodPressureInputType(String inputType) {
    appPreference.setData("lastOpenedBloodPressureInputType", inputType);
  }

  static void clearLastOpenedBloodPressureInputType() {
    appPreference.removeData("lastOpenedBloodPressureInputType");
  }

  // Check to show heart rate input with blood pressure
  static Future<bool?> getInputHeartRateWithBloodPressure() async {
    String? inputHeartRateWithBloodPressure =
        appPreference.getData("inputHeartRateWithBloodPressure");
    return inputHeartRateWithBloodPressure != null
        ? inputHeartRateWithBloodPressure == "true"
        : null;
  }

  static void setInputHeartRateWithBloodPressure(bool input) {
    appPreference.setData("inputHeartRateWithBloodPressure", input.toString());
  }

  static void clearInputHeartRateWithBloodPressure() {
    appPreference.removeData("inputHeartRateWithBloodPressure");
  }

  static Future<bool> logout(
      {bool isNavigateToStepListScreen = true, bool isSync = false}) async {
    try {
      if (isNavigateToStepListScreen) {
        navigatorKey.currentState!.popUntil((route) => route.isFirst);
        navigatorKey.currentState!
            .pushReplacementNamed(NavigatorName.step_list);
      }
      userInfo = null;
      appPreference.setData(Const.hasInputedWaist, false);
      // Clear the cached home (incl. hasBundle) before any network call
      // below can throw and skip it — otherwise the next account to log in
      // on this device first-paints the previous user's bundle state.
      await deleteHomeData();
      // Same reason: cached appointments belong to this account.
      await BookingRepository.instance.clearUserData();
      await FetchClient().checkNetwork();
      // Clear Branch user identity so future deep links are attributed correctly
      FlutterBranchSdk.logout();
      await LoginClient().logout();
      await clearToken();
      await clearRefreshToken();
      await clearIsSyncing();
      if (!isSync) await clearZaloId();
      // appPreference.setData("valueOfClickShortGuide", "0 0 0 0 0 0 0");
      isOwnPackage = false;
      appPreference.removeData("hasNewReports");
      appPreference.removeData("reports");
      appPreference.removeData("user");
      clearLastOpenedGlucoseInputType();
      CalendarBookingCubit.myCalendar = null;
      CalendarBookingCubit.updateCount = 0;
      final GoogleSignIn _googleSignIn = GoogleSignIn();
      _googleSignIn.signOut();
      await clearZaloGroup();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveLocationPreferences(Position position) async {
    try {
      appPreference.setData(
          'position', "${position.latitude},${position.longitude}");
    } catch (error) {}
  }

  static Future<String?> getPositionPreferences() async {
    final position = appPreference.getData('position') ?? '';
    Console.log("getPositionPreferences", position);

    return position;
  }
}
