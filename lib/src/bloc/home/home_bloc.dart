import 'dart:async';

import 'package:bot_toast/bot_toast.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/app_sharing.dart';
import 'package:medical/src/app_setting/branchio_link_config.dart';
import 'package:medical/src/modal/error/error_model.dart';
import 'package:medical/src/modal/home/home_model.dart';
import 'package:medical/src/modal/home/last_reading.dart';
import 'package:medical/src/modal/learning/learning_post_model.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/learning_post_response.dart';
import 'package:medical/src/model/response/lesson_section_list_response.dart';
import 'package:medical/src/model/response/smart_goal_list_reponse.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/repo/home/home_client.dart';
import 'package:medical/src/repo/learning/learning_client.dart';
import 'package:medical/src/repo/user/user_client.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/utils/date_utils.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/helper/helper.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:medical/src/widget/home/schema/home_schema.dart';
import 'package:medical/src/widget/home/home_mock.dart';
import 'package:medical/src/widget/home/home_view_flags.dart';
import 'package:medical/src/widget/my_plan_screens/activity_tab/activity_tab/models/schedule_type.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medical/src/utils/api_error.dart';

part 'home_bloc_event.dart';
part 'home_bloc_state.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  /// Set once `LearningPost/Active` answers 400/404, so later Home loads go
  /// straight to the legacy per-position calls. Per bloc, so a 401 from an
  /// expired session (also mapped to UnauthorizedRequest) doesn't outlive it.
  bool _activePostsUnsupported = false;

  HomeBloc() : super(HomeInitial()) {
    add(FetchHome());
  }
  final timeToRetry = 10;
  final DateFormat _reminderFormatter = DateFormat("h:mm");

  HomeLoaded? _cached;
  bool _firstLoad = false;
  bool _hasWeightRecord = false;

  /// Activities fetched from the network in this session. Until then the
  /// card shows its loading state: cached activities belong to the day (and
  /// app version) they were saved on, so painting them shows stale items.
  bool _activitiesFresh = false;

  int get _currentWeek {
    if (AppSettings.userInfo?.ownPackage?.ownRoadmap?.currentWeek != null) {
      int week = AppSettings.userInfo!.ownPackage!.ownRoadmap!.currentWeek!;
      return week < 0 ? 0 : week;
    }
    return 0;
  }

  @override
  Stream<HomeState> mapEventToState(HomeEvent event) async* {
    if (event is HomeFetchActivityEvent) {
      yield* _fetchActivities();
    } else if (event is HomeFetchReminderEvent) {
      yield* _fetchReminders();
    } else if (event is HomeFetchLessonEvent) {
      yield* _fetchLessons();
    } else if (event is HomeFetchNewsEvent) {
      yield* _fetchNews();
    } else if (event is HomeFetchBannersEvent) {
      yield* _fetchBanners();
    } else if (event is FetchHome) {
      // Fetch all data
      yield* _fetchHomes();
    }
    // if (event is SyncHealthApp) {
    //   yield* _syncHealthApp();
    // }
  }

  Stream<HomeState> _fetchHomes() async* {
    // init load from cache
    if (_cached == null) {
      // try first load from cache (shared preference)
      try {
        // try to load from cache
        final model =
            (AppSettings.popPrecachedHome() ?? await AppSettings.getHome());
        if (model != null) {
          AppSettings.setHasBundleFromCache(model.hasBundle);
          // if have cache
          _cached = HomeLoaded(
            model: model,
            // Not model.activities: see _activitiesFresh.
            activities: const [],
            reminders: model.reminders,
            activityLoading: true,
            measurementLoading: false,
            reminderLoading: false,
          );
          yield _cached!;
        } else {
          // if no cache
          _firstLoad = true;
          yield HomeLoading(model: null);
        }
        _hasWeightRecord = model?.weightCard?.weight != null &&
            model?.weightCard?.weight != 0.0;
      } catch (e, s) {
        // init load failed
        TrackingManager.recordError(e, s);
      }
    }

    final client = HomeClient();

    int retry = 1;
    while (retry <= 3) {
      try {
        // Load measurements
        final home = await client.fetchHomes();
        // Network always wins over the cached first paint, and is persisted
        // immediately (not only at the full saveHome() below, which a later
        // failure in this try-block can skip).
        AppSettings.setHasBundleFromServer(home.hasBundle);
        _hasWeightRecord =
            home.weightCard?.weight != null && home.weightCard?.weight != 0.0;
        home.inlineMeasurements = _castInlineMeasurements(home);
        home.measurements = await _castMeasurements(home);
        // at this point, home will lost "activities" data
        HomeLoaded currentState =
            (_cached?.copyWith(model: home) ?? HomeLoaded(model: home))
                .copyWith(
          measurementLoading: false,
          activityLoading: _firstLoad || !_activitiesFresh,
          reminderLoading: _firstLoad,
        );
        yield currentState;

        // Reminders, activities and the events & news carousel are
        // independent of each other and of the measurements load above, so
        // their requests run concurrently: each `_fetchXPatch()` starts its
        // network call immediately, and the total wait is roughly the slowest
        // one. (Home no longer shows lessons, so they aren't fetched here.)
        final remindersFuture = _fetchRemindersPatch();
        final activitiesFuture = _fetchActivitiesPatch();
        final newsAndBannersFuture = _fetchNewsAndBannersPatch();

        // Events & news (one /App/LearningPost/Active call, banner + news
        // posts merged — see _fetchNewsAndBannersPatch) apply first.
        currentState = (await newsAndBannersFuture)(currentState);
        yield currentState;

        currentState = (await remindersFuture)(currentState);
        // set "reminders" data
        home.reminders = currentState.reminders;
        yield currentState;

        currentState = await (await activitiesFuture)(currentState);
        _activitiesFresh = true;
        // set "activities" data
        home.activities = currentState.activities;
        yield currentState;

        // then do cache — only after reminders/activities are attached to
        // `home`, same invariant as before, so a cold-start cache read has
        // both populated.
        AppSettings.saveHome(home.toJson()).catchError((e) {
          print(e);
          return true;
        });

        // // load customer receives user
        // yield* _fetchCustomerReceivesUser();

        _firstLoad = false;
        _cached = currentState;

        break; // Break the loop if successful
      } catch (e, _) {
        if (e is Error) {
          await Future.delayed(Duration(seconds: timeToRetry));
        } else {
          yield HomeError(
              message: apiErrorMessage(e));
          break; // Break the loop if a non-retryable error occurs
        }
      }
      retry++;
    }

    if (retry == 10) {
      yield HomeError(message: "Maximum retry limit reached");
    }
  }

  // ---------------------------------------------------------------------
  // Standalone event handlers below (`_fetchActivities`, `_fetchReminders`,
  // `_fetchNews`, `_fetchBanners`, `_fetchLessons`) are thin wrappers: they
  // read the live `state`, apply the corresponding `_fetchXPatch()`, and
  // yield once — same observable contract as before. The actual fetch +
  // business logic for each domain now lives ONLY in the matching
  // `_fetchXPatch()` method below it, so `_fetchHomes()` can fire all 5
  // concurrently without duplicating this logic in two places.
  //
  // Of the five, only `HomeFetchActivityEvent` is ever actually dispatched
  // (from home_v2.dart, for "back_to_home"/"refresh_home_activity"). The
  // other four events are wired into `mapEventToState` but never `.add()`-ed
  // anywhere in the app today — kept working regardless, in case that
  // changes.
  // ---------------------------------------------------------------------

  Stream<HomeState> _fetchActivities() async* {
    final patch = await _fetchActivitiesPatch();
    yield await patch(state as HomeLoaded);
  }

  Stream<HomeState> _fetchReminders() async* {
    final patch = await _fetchRemindersPatch();
    yield patch(state as HomeLoaded);
  }

  Stream<HomeState> _fetchNews() async* {
    final patch = await _fetchNewsPatch();
    yield patch(state as HomeLoaded);
  }

  Stream<HomeState> _fetchBanners() async* {
    final patch = await _fetchBannersPatch();
    yield patch(state as HomeLoaded);
  }

  Stream<HomeState> _fetchLessons() async* {
    final patch = await _fetchLessonsPatch();
    yield patch(state as HomeLoaded);
  }

  /// Today's activities, the same two lists the Program tab ("Hoạt động")
  /// shows for today: `daily`, then the week's not-completed activities
  /// (`activitiesNotCompleteInWeekly`, progress != 1). Not `weekly`: that is
  /// the whole week's roadmap (with duplicates), which the Program tab no
  /// longer shows, so Home listed lessons the Program tab didn't.
  @visibleForTesting
  static List<SmartGoalList> todayGoals({
    List<SmartGoalList?>? daily,
    List<SmartGoalList?>? notCompleteInWeek,
  }) {
    final result = <SmartGoalList>[];
    final ids = <String>{};
    void add(SmartGoalList goal) {
      if (goal.id == null || !ids.add(goal.id!)) return;
      result.add(goal);
    }

    for (final goal in daily ?? const <SmartGoalList?>[]) {
      if (goal != null) add(goal);
    }
    for (final goal in notCompleteInWeek ?? const <SmartGoalList?>[]) {
      if (goal != null && goal.progress != 1) add(goal);
    }
    return result;
  }

  /// Fires the "today's activities" network call immediately and returns an
  /// applier that computes the resulting state. Split in two like this
  /// (fetch now, apply later) so `_fetchHomes()` can kick this off at the
  /// same time as reminders/banners/news/lessons instead of waiting for
  /// each in turn.
  ///
  /// The applier itself is `async` (unlike the other four patches) because
  /// whether the fallback "target recommendation" call is needed depends on
  /// `currentState.activities` *at apply time* — exactly the same
  /// dependency the original sequential code had — so that decision (and
  /// the fallback call itself) has to happen inside the applier, not in the
  /// eager part.
  Future<Future<HomeLoaded> Function(HomeLoaded)>
      _fetchActivitiesPatch() async {
    final repository = AppRepository();
    // QA-only: `--dart-define=HOME_ACTIVITY_DAY_OFFSET=-1` loads yesterday's
    // activities so a test account with a full day can be inspected.
    // Defaults to 0, so release builds are unaffected.
    const dayOffset = int.fromEnvironment('HOME_ACTIVITY_DAY_OFFSET');
    final now = DateTime.now().add(const Duration(days: dayOffset));
    final dateTime0 = DateTime.utc(now.year, now.month, now.day, 0, 0, 0);
    final currentDay = DateUtil.getDayInMillis(dateTime0);

    ApiResult<SmartGoalListReponse>? apiResult;
    try {
      apiResult = await repository.getListSmartGoal(
          day: currentDay, week: _currentWeek);
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    }

    return (HomeLoaded state) async {
      HomeLoaded currentState = state;
      if (apiResult != null) {
        apiResult.when(
          success: (SmartGoalListReponse response) {
            List<HomeActivityData> combinedActivities = [];
            final goals = todayGoals(
              daily: response.data?.daily,
              notCompleteInWeek: response.data?.activitiesNotCompleteInWeekly,
            );
            if (goals.isNotEmpty) {
              combinedActivities.addAll(goals.map((e) {
                final ScheduleType type =
                    ScheduleTypeExtend.getTypeFromIndexWithLessonData(e.type,
                        lessonData: e.lessonData,
                        lessonNested: e.lesson,
                        activityName: e.name,
                        activityDescription: e.description);
                return HomeActivityData(
                  id: e.id!,
                  icon: type.icon,
                  title: e.name ?? type.title,
                  type: type,
                  smartGoal: e,
                  description: e.description,
                );
              }));
              bool isCompletedAll = combinedActivities.isEmpty ||
                  combinedActivities
                      .every((element) => element.smartGoal.state == 1);
              bool stillLoading = isCompletedAll;
              currentState = currentState.copyWith(
                activities: combinedActivities,
                activityLoading: _firstLoad && stillLoading,
              );
            } else {
              currentState =
                  currentState.copyWith(activityLoading: false, activities: []);
            }
          },
          failure: (error) {
            TrackingManager.recordError(error, null);
            currentState = currentState.copyWith(activityLoading: false);
          },
        );
      } else {
        // The primary call itself threw (already logged above) — leave
        // whatever activities currentState already has untouched, same as
        // the original `failure` branch did.
        currentState = currentState.copyWith(activityLoading: false);
      }

      // check fetch target recommendation
      bool needFetchRecommend =
          currentState.activities == null || currentState.activities!.isEmpty;
      // or completed all
      needFetchRecommend = needFetchRecommend ||
          currentState.activities!
              .every((element) => element.smartGoal.state == 1);

      // do fetch target recommendation
      if (needFetchRecommend) {
        try {
          final targetRecommend =
              await HomeClient().fetchTargetRecommendation(week: _currentWeek);
          if (targetRecommend != null) {
            // If have target recommendation => override
            final ScheduleType type =
                ScheduleTypeExtend.getTypeFromIndex(targetRecommend.type);
            final activity = HomeActivityData(
              id: '####',
              icon: type.icon,
              title: targetRecommend.title,
              type: type,
              smartGoal: SmartGoalList(
                  state: targetRecommend.type == 29 ? 1 : 0,
                  type: targetRecommend.type),
            );
            currentState = currentState
                .copyWith(activities: [activity], activityLoading: false);
          } else {
            // else, just keep the current state, stop loading
            currentState = currentState.copyWith(activityLoading: false);
          }
        } catch (e, s) {
          TrackingManager.recordError(e, s);
          currentState = currentState.copyWith(activityLoading: false);
        }
      }
      return currentState;
    };
  }

  /// Fires the reminders network call immediately; returns a sync applier
  /// (reminders never need a second, dependent call the way activities do).
  Future<HomeLoaded Function(HomeLoaded)> _fetchRemindersPatch() async {
    try {
      final remindersResponse =
          (await UserClient().fetchScheduleRemindersForHomePage())
              .where((e) => e.isActive != false)
              .toList();
      if (remindersResponse.isNotEmpty) {
        final reminders = remindersResponse.map((e) {
          final time = DateUtil.parseTimespanToDateTime(e.time).toLocal();
          final timeString = _reminderFormatter.format(time);

          return HomeReminderData(
            id: e.id,
            icon: R.drawable.ic_reminder,
            title: e.name,
            time: timeString +
                " " +
                (e.timeFrameName?.toLowerCase() ?? "hôm nay"),
            navigatorName: "TODO",
          );
        }).toList();
        return (HomeLoaded state) =>
            state.copyWith(reminders: reminders, reminderLoading: false);
      }
      return (HomeLoaded state) =>
          state.copyWith(reminders: [], reminderLoading: false);
    } catch (e, s) {
      // Reminders failing shouldn't take down the rest of the home screen —
      // leave whatever reminders are already showing (e.g. from cache) and
      // just stop the spinner. The original sequential version had no
      // try/catch here at all, so this exception would have propagated up
      // and shown a full-screen HomeError instead — this is a deliberate,
      // narrow improvement, not just a refactor.
      TrackingManager.recordError(e, s);
      return (HomeLoaded state) => state.copyWith(reminderLoading: false);
    }
  }

  /// Fetches the merged active-post list once (backend now returns banner
  /// and news posts from the same /App/LearningPost/Active call, each
  /// tagged with the slot(s) it belongs to via `positions`) — replaces the
  /// old pair of position=1 (news) / position=9 (banner) requests.
  /// Null when the call fails (or answers without `data`). An empty list
  /// means the endpoint works but has no posts — no fallback then.
  Future<List<LearningPostModel>?> _fetchActiveLearningPosts() async {
    if (_activePostsUnsupported) return null;
    try {
      final ApiResult<LearningPostListResponse> apiResult =
          await AppRepository().getActiveLearningPosts();
      List<LearningPostModel>? posts;
      apiResult.when(success: (LearningPostListResponse response) {
        posts = response.data;
      }, failure: (error) {
        // 400 (mapped to UnauthorizedRequest) / 404: not deployed on this
        // backend. Expected, so not reported; skip it for the session.
        if (error is UnauthorizedRequest || error is NotFound) {
          _activePostsUnsupported = true;
        } else {
          TrackingManager.recordError(error, null);
        }
      });
      return posts;
    } catch (e, s) {
      TrackingManager.recordError(e, s);
      return null;
    }
  }

  /// Legacy per-position call (`App/LearningPost?Position=`); empty on error.
  Future<List<LearningPostModel>> _fetchPostsAt(int position) async {
    try {
      final apiResult = await AppRepository().getBanners(position: position);
      return apiResult.when(
        success: (LearningPostListResponse response) => response.data ?? [],
        failure: (error) {
          TrackingManager.recordError(error, null);
          return <LearningPostModel>[];
        },
      );
    } catch (e, s) {
      TrackingManager.recordError(e, s);
      return [];
    }
  }

  /// Posts of one [position], from `LearningPost/Active` or, when it fails,
  /// the legacy per-position call.
  Future<List<LearningPostModel>> _fetchPostsFor(int position) async {
    final active = await _fetchActiveLearningPosts();
    if (active == null) return _fetchPostsAt(position);
    return active.where((p) => p.positions.contains(position)).toList();
  }

  /// Banner (9) and news (1) posts for "Sự kiện & Tin nổi bật". Falls back to
  /// the two legacy per-position calls (banners first) when
  /// `LearningPost/Active` fails — it isn't deployed on every backend yet
  /// (prod answers 400, ERR-2). Legacy items may lack `positions`, so they
  /// aren't filtered by it.
  Future<List<LearningPostModel>> _fetchHomePosts() async {
    final active = await _fetchActiveLearningPosts();
    if (active != null) {
      return active
          .where((p) => p.positions.contains(9) || p.positions.contains(1))
          .toList();
    }
    final results = await Future.wait([_fetchPostsAt(9), _fetchPostsAt(1)]);
    return [...results[0], ...results[1]];
  }

  /// Fires the merged banners+news call immediately; returns a sync applier
  /// that sets both fields from the one response. Used by `_fetchHomes()`.
  Future<HomeLoaded Function(HomeLoaded)> _fetchNewsAndBannersPatch() async {
    final posts = await _fetchHomePosts();
    // "Sự kiện & Tin nổi bật": banner (9) and news (1) posts in one carousel,
    // backend order kept, each post once.
    final seen = <String>{};
    var news =
        posts.where((p) => p.id == null || seen.add(p.id!)).toList();
    // QA: no posts at all (e.g. both calls fail); show sample cards.
    if (news.isEmpty && HomeMock.enabled) news = HomeMock.samplePosts();
    return (HomeLoaded state) =>
        news.isEmpty ? state : state.copyWith(news: news);
  }

  /// Fires the "featured news" network call immediately; returns a sync
  /// applier. Only reachable via the currently-unused HomeFetchNewsEvent —
  /// `_fetchHomes()` uses the merged `_fetchNewsAndBannersPatch()` above.
  Future<HomeLoaded Function(HomeLoaded)> _fetchNewsPatch() async {
    final news = await _fetchPostsFor(1);
    if (news.isNotEmpty) {
      return (HomeLoaded state) => state.copyWith(news: news);
    }
    return (HomeLoaded state) => state;
  }

  /// Fires the banners network call immediately; returns a sync applier.
  /// Only reachable via the currently-unused HomeFetchBannersEvent —
  /// `_fetchHomes()` uses the merged `_fetchNewsAndBannersPatch()` above.
  Future<HomeLoaded Function(HomeLoaded)> _fetchBannersPatch() async {
    final banners = await _fetchPostsFor(9);
    if (banners.isNotEmpty) {
      return (HomeLoaded state) => state.copyWith(banners: banners);
    }
    return (HomeLoaded state) => state;
  }

  /// Fires the lessons network call immediately; returns a sync applier.
  Future<HomeLoaded Function(HomeLoaded)> _fetchLessonsPatch() async {
    final learningClient = LearningClient();
    final lessonsResponse =
        await learningClient.fetchLesson(week: _currentWeek).catchError((e, s) {
      TrackingManager.recordError(e, s);
      return <LessonModel>[];
    }, test: (error) => true);
    return (HomeLoaded state) => state.copyWith(lessons: lessonsResponse);
  }

  Future<void> shareLesson(String lessonId, BuildContext context) async {
    try {
      BotToast.showLoading();
      final ApiResult<LessonSectionListResponse> apiResult =
          await AppRepository().getListLessonSection(lessonId);
      List<LessonSectionItem>? lessonSections;
      String? featureImage;
      String? lessonDescription;
      apiResult.when(success: (LessonSectionListResponse response) {
        lessonSections = response.data?.lessonSections
            ?.where((e) => e != null)
            .map((e) => e!)
            .toList();
        lessonDescription = response.data?.description;
        featureImage = response.data?.image?.url;
      }, failure: (error) {
        TrackingManager.recordError(error, null);
      });
      final lessons = lessonSections ?? [];
      if (lessons.isNotEmpty) {
        // Do share
        final lesson = lessons.first;
        String shareLink = await BranchioLinkConfig.instance
            .createShareLessonLink(
                lesson: lesson,
                featureImage: featureImage,
                lessonDescription: lessonDescription);
        AppShare.instance.lessonDetail(context, shareLink, lesson.name ?? "");
      }
    } catch (e, s) {
      TrackingManager.recordError(e, s);
    } finally {
      BotToast.closeAllLoading();
    }

    return;
  }

  // Stream<HomeState> _syncHealthApp() async* {}

  List<HomeMeasurementIndex> getAllMeasurements() {
    String weightNavigatorName =
        _hasWeightRecord ? NavigatorName.bmiInputPage : NavigatorName.add_bmi;

    return [
      HomeMeasurementIndex(
        title: R.string.duong_huyet.tr(),
        icon: R.icons.ic_nv_duong_huyet,
        navigatorName: NavigatorName.add_blood_sugar_new,
        args: {'type': 'input'},
      ),
      HomeMeasurementIndex(
        title: R.string.huyet_ap.tr(),
        icon: R.icons.ic_nv_huyet_ap,
        navigatorName: NavigatorName.add_blood_pressure,
        args: {'type': 'input', 'id': null},
      ),
      HomeMeasurementIndex(
        title: R.string.van_dong.tr(),
        icon: R.icons.ic_nv_van_dong,
        navigatorName: NavigatorName.exercrise_onboarding,
        // args: {'type': 'input'},
      ),
      HomeMeasurementIndex(
        title: R.string.dinh_duong.tr(),
        icon: R.icons.ic_nv_dinh_duong,
        navigatorName: NavigatorName.add_food,
        args: {'type': 'input'},
      ),
      // HomeMeasurementIndex(
      //   title: R.string.cam_xuc.tr(),
      //   icon: R.drawable.ic_home_measurement_emotion,
      //   navigatorName: NavigatorName.add_emo,
      //   args: {'type': 'input', 'id': null},
      // ),
      HomeMeasurementIndex(
        title: R.string.hba1c.tr(),
        icon: R.icons.ic_nv_hba1c,
        navigatorName: NavigatorName.add_hba1c,
        args: {'type': 'input', 'id': null},
      ),
      HomeMeasurementIndex(
        title: R.string.can_nang.tr(),
        icon: R.icons.ic_nv_can_nang,
        navigatorName: weightNavigatorName,
        args: {'type': 'input'},
      ),
    ];
  }

  int _haveValueTitleColor = 0xFF008479;
  int _noValueTitleColor = 0xFF9C9C9C;
  int _noValueColor = 0xFF172823;
  int _convertHexStringToInt(String hexString) {
    // from "#000000" to "0xFF000000"
    if (hexString.isEmpty) return _noValueColor;
    return int.parse("0xFF" + hexString.substring(1));
  }

  List<HomeMeasurementInlineData>? _castInlineMeasurements(HomeModel? model) {
    // Hb1Ac
    // Check both index value and createDateTime to determine if there's real data
    // Backend may return default value (e.g., 9.0) even when there's no actual data
    // createDateTime will be null or 0 when there's no data

    // Debug log to check actual values
    print('🔍 HbA1C Data Check:');
    print('  index: ${model?.hbA1CIndex.index}');
    print('  createDateTime: ${model?.hbA1CIndex.createDateTime}');
    print('  color: ${model?.hbA1CIndex.color}');

    // Check if there's real data:
    // 1. Index must exist and > 0
    // 2. CreateDateTime must exist and > 0 (not null or 0)
    // 3. Exclude default value of 9.0 when createDateTime is null/0
    final hasValidDateTime = model?.hbA1CIndex.createDateTime != null &&
        model!.hbA1CIndex.createDateTime! > 0;

    final haveHba1c = model?.hbA1CIndex.index != null &&
        model!.hbA1CIndex.index! > 0 &&
        hasValidDateTime;

    print('  hasValidDateTime: $hasValidDateTime');
    print('  haveHba1c: $haveHba1c');

    final hba1c = HomeMeasurementInlineData(
      title: "HbA1C",
      titleColor: haveHba1c ? _haveValueTitleColor : _noValueTitleColor,
      value: haveHba1c ? roundNumber(model.hbA1CIndex.index!) : "--",
      color: model?.hbA1CIndex.color != null
          ? _convertHexStringToInt(model!.hbA1CIndex.color!)
          : _noValueColor,
      unit: model?.hbA1CIndex.unit ?? "%",
      navigatorName: haveHba1c
          ? NavigatorName.detail_hba1c
          : NavigatorName.hba1c_intro_1st_page,
      args: null,
    );

    // Weight
    final haveWeight =
        model?.weightCard?.weight != null && model!.weightCard!.weight! > 0;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool(Const.hasWeightRecord, haveWeight);
    });
    // Weight and BMI open the same dashboard, so both carry the weight.
    Map<String, dynamic> weightArgs() => LastReading(
          value: roundNumber(model!.weightCard!.weight!),
          unit: model.weightCard!.unit ?? 'kg',
          measuredAt: model.weightCard!.weightDateTime,
        ).toArgs();
    final weight = HomeMeasurementInlineData(
      title: "Cân nặng",
      icon: R.drawable.ic_home_weight,
      titleColor: haveWeight ? _haveValueTitleColor : _noValueTitleColor,
      value: haveWeight ? roundNumber(model.weightCard!.weight!) : "--",
      color: model?.weightCard?.weightColorCode != null
          ? 0xFF008479
          : _noValueColor,
      unit: model?.weightCard?.unit ?? "kg",
      navigatorName: NavigatorName.add_bmi,
      args: haveWeight ? weightArgs() : {'type': 'input'},
    );

    // BMI
    final haveBmi = model?.bmiCard != null && model!.bmiCard!.bmi > 0;
    final bmi = HomeMeasurementInlineData(
      title: "BMI",
      titleColor: haveBmi ? _haveValueTitleColor : _noValueTitleColor,
      value: haveBmi ? roundNumber(model.bmiCard!.bmi) : "--",
      unit: model?.bmiCard?.unit ?? "kg/m²",
      color: model?.bmiCard?.color != null
          ? _convertHexStringToInt(model!.bmiCard!.color)
          : _noValueColor,
      navigatorName: NavigatorName.add_bmi,
      args: haveBmi
          ? (haveWeight ? weightArgs() : null)
          : {'type': 'input'},
    );

    return [
      hba1c,
      weight,
      bmi,
    ];
  }

  Future<List<HomeMeasurementData>?> _castMeasurements(HomeModel? model) async {
    // Glucose
    final haveGlucose =
        model?.glucoseIndex.index != null && model!.glucoseIndex.index! > 0;
    final glucose = HomeMeasurementData(
      title: R.string.duong_huyet.tr(),
      titleColor: haveGlucose ? _haveValueTitleColor : _noValueTitleColor,
      icon: haveGlucose
          ? R.drawable.ic_home_measurement_glucose
          : R.drawable.ic_home_measurement_glucose_inactive,
      value1: haveGlucose ? roundNumber(model.glucoseIndex.index!) : "--",
      value1Color: haveGlucose
          ? _convertHexStringToInt(model.glucoseIndex.color!)
          : _noValueColor,
      value2: null,
      value2Color: null,
      unit: model?.glucoseIndex.unit ?? 'mmol/l',
      navigatorName: haveGlucose
          ? NavigatorName.detail_blood_sugar
          : NavigatorName.add_blood_sugar_new,
      args: haveGlucose
          ? LastReading(
              value: roundNumber(model.glucoseIndex.index!),
              unit: model.glucoseIndex.unit,
              measuredAt: model.glucoseIndex.createDateTime,
            ).toArgs()
          : {'type': 'input'},
    );

    // Blood Pressure
    final hasValidDateTime = model?.bloodPressureIndex.createDateTime != null &&
        model!.bloodPressureIndex.createDateTime! > 0;

    print('🔍 Blood Pressure Data Check:');
    print('  systolic: ${model?.bloodPressureIndex.systolic}');
    print('  diastolic: ${model?.bloodPressureIndex.diastolic}');
    print('  createDateTime: ${model?.bloodPressureIndex.createDateTime}');
    print('  hasValidDateTime: $hasValidDateTime');

    final systolic = model?.bloodPressureIndex.systolic;
    final diastolic = model?.bloodPressureIndex.diastolic;

    // final isDefaultValue = (systolic != null && diastolic != null) &&
    //     ((systolic == 120.0 || systolic == 120) &&
    //         (diastolic == 90.0 || diastolic == 90));

    // print('  isDefaultValue: $isDefaultValue');

    final haveBloodPressure = systolic != null &&
            systolic > 0 &&
            diastolic != null &&
            diastolic > 0 &&
            hasValidDateTime
        // &&
        // !isDefaultValue
        ;

    print('  haveBloodPressure: $haveBloodPressure');
    final bloodPressure = HomeMeasurementData(
      title: R.string.huyet_ap.tr(),
      titleColor: haveBloodPressure ? _haveValueTitleColor : _noValueTitleColor,
      icon: haveBloodPressure
          ? R.drawable.ic_home_measurement_blood
          : R.drawable.ic_home_measurement_blood_inactive,
      value1: haveBloodPressure
          ? roundNumber(model.bloodPressureIndex.systolic!)
          : "--",
      value1Color:
          haveBloodPressure && model.bloodPressureIndex.colorSystolic != null
              ? _convertHexStringToInt(model.bloodPressureIndex.colorSystolic!)
              : _noValueColor,
      value2: haveBloodPressure
          ? roundNumber(model.bloodPressureIndex.diastolic!)
          : null,
      value2Color:
          haveBloodPressure && model.bloodPressureIndex.colorDiastolic != null
              ? _convertHexStringToInt(model.bloodPressureIndex.colorDiastolic!)
              : null,
      unit: model?.bloodPressureIndex.unit ?? "mmHg",
      // Any value opens the dashboard; the intro is for users who never
      // measured. Older than 90 days: the dashboard shows the last reading.
      navigatorName: haveBloodPressure
          ? NavigatorName.detail_blood_pressure
          : NavigatorName.add_blood_pressure,
      args: haveBloodPressure
          ? LastReading(
              value: '${roundNumber(systolic)}/${roundNumber(diastolic)}',
              unit: model.bloodPressureIndex.unit ?? 'mmHg',
              measuredAt: model.bloodPressureIndex.createDateTime,
            ).toArgs()
          : {'type': 'input'},
    );

    // Exercise
    final haveExercise =
        (model?.exercise?.index != null && model!.exercise!.index! > 0) ||
            model?.exercise?.isDataNotEmpty == true;
    final exercise = HomeMeasurementData(
      title: R.string.van_dong.tr(),
      titleColor: haveExercise ? _haveValueTitleColor : _noValueTitleColor,
      icon: haveExercise
          ? R.drawable.ic_home_measurement_exercise
          : R.drawable.ic_home_measurement_exercise_inactive,
      value1: haveExercise ? roundNumber(model?.exercise!.index ?? 0) : "--",
      value1Color: haveExercise ? _haveValueTitleColor : _noValueColor,
      value2: null,
      value2Color: null,
      unit: model?.exercise?.unit ?? "kcal",
      navigatorName: haveExercise
          ? NavigatorName.exercrise_dashboard
          : NavigatorName.exercrise_onboarding,
      args: haveExercise
          ? LastReading(
              value: roundNumber(model?.exercise?.index ?? 0),
              unit: model?.exercise?.unit ?? 'kcal',
              measuredAt: model?.exercise?.createDateTime,
            ).toArgs()
          : {'type': 'input'},
    );

    // Nutrition (Food)
    final double displayEnergy = model?.energyCard?.consumedEnergy ?? 0;
    final haveNutrition = model != null && HomeViewFlags.hasNutrition(model);
    final nutrition = HomeMeasurementData(
      title: R.string.dinh_duong.tr(),
      titleColor: haveNutrition ? _haveValueTitleColor : _noValueTitleColor,
      icon: haveNutrition
          ? R.drawable.ic_home_measurement_nutrition
          : R.drawable.ic_home_measurement_nutrition_inactive,
      value1: haveNutrition ? roundNumber(displayEnergy) : "--",
      value1Color: haveNutrition ? _haveValueTitleColor : _noValueColor,
      value2: null,
      value2Color: null,
      unit: model?.energyCard?.unit ?? "kcal",
      navigatorName: haveNutrition
          ? NavigatorName.detail_food
          : NavigatorName.nutrient_intro_1st_page,
      args: haveNutrition
          ? LastReading(
              value: roundNumber(displayEnergy),
              unit: model.energyCard?.unit ?? 'kcal',
              measuredAt: model.energyCard?.consumedEnergyDateTime,
            ).toArgs()
          : null,
    );

    // Emotion
    // final haveEmotion = model?.emotionCard?.details != null &&
    //     model!.emotionCard!.details!.isNotEmpty;
    // final emotion = HomeMeasurementData(
    //   title: "Cảm Xúc",
    //   titleColor: haveEmotion ? _haveValueTitleColor : _noValueTitleColor,
    //   icon: haveEmotion
    //       ? R.drawable.ic_home_measurement_emotion
    //       : R.drawable.ic_home_measurement_emotion_inactive,
    //   value1: haveEmotion ? model.emotionCard!.details![0].text : "--",
    //   value1Color: haveEmotion ? _haveValueTitleColor : _noValueColor,
    //   value2: null,
    //   value2Color: null,
    //   unit: "",
    //   navigatorName:
    //       haveEmotion ? NavigatorName.detail_emotion : NavigatorName.add_emo,
    //   args: haveEmotion ? null : {'type': 'input'},
    // );

    // Compose
    return [
      glucose,
      bloodPressure,
      exercise,
      nutrition,
      // if (haveEmotion) emotion,
    ];
  }
}
