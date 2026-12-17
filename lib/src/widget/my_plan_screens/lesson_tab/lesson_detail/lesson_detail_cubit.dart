import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/request/send_feedback_course_request.dart';
import 'package:medical/src/model/request/update_lesson_section_request.dart';
import 'package:medical/src/model/response/common_response.dart';
import 'package:medical/src/model/response/lesson_section_list_response.dart';
import 'package:medical/src/model/response/smart_goal_list_reponse.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/repo/home/home_client.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/my_plan_screens/activity_tab/activity_tab/models/schedule_type.dart';

import 'lesson_detail_state.dart';
import 'models/audio_manager.dart';
import 'models/section_status_data.dart';
import 'models/lesson_video_handle.dart';

class LessonDetailCubit extends Cubit<LessonDetailState> {
  LessonDetailCubit(this.repository) : super(const LessonDetailInitial());

  final AppRepository repository;
  late final String lessonId;

  String? path = '';

  List<LessonSectionItem?> sectionList = [];
  LessonSectionListResponseData? lessonDetail;
  LessonSectionListResponseDataLessonReviews? review;
  bool? isEnabledRating;
  int currentSection = 0;
  LessonVideoHandle? videoManager;
  AudioManager? audioManager;
  SectionStatusData? sectionStatus;
  String? featureImage;
  String? lessonDescription;
  int percentComplete = 0;

  bool isQuizLesson = false;

  bool alreadyDoneLesson = true;

  /// The lesson loaded and every section was already complete. Not true for
  /// a failed load or a quiz-only lesson: both leave sectionList empty, and
  /// alreadyDoneLesson defaults to true.
  bool get _completedOnOpen => alreadyDoneLesson && sectionList.isNotEmpty;

  LessonSectionItem? get currentSectionDetail =>
      sectionList.isEmpty ? null : sectionList[currentSection];

  String get sectionPosition =>
      '${sectionList.isEmpty ? 0 : currentSection + 1}/${sectionList.length}';

  bool get isLastSection => currentSection >= (sectionList.length - 1);

  bool get isFirstSection => currentSection <= 0;

  bool get reviewed => review?.rating != null;

  bool get showQuizLesson =>
      currentSectionDetail?.type == Const.LESSON_SECTION_TYPE_QUIZ ||
      isQuizLesson;

  void onChangeSection(BuildContext context, int newSection,
      {bool isFromList = false, SmartGoalList? smartGoal}) async {
    //Check can complete the lesson and make sure that user tapped next button
    if (isAllSectionCompleted &&
        newSection > currentSection &&
        !alreadyDoneLesson) {
      checkSectionComplete();
      if (isAllSectionCompleted && currentSection == (sectionList.length - 1)) {
        Observable.instance
            .notifyObservers([], notifyName: "refresh_home_activity");
        Observable.instance
            .notifyObservers([], notifyName: "refresh_lesson_tab");
        Observable.instance
            .notifyObservers([], notifyName: "goal_calo_changed");
        emit(LessonDetailCompleted(showPopupShare: showQuizLesson == false));
        return;
      }
    }

    if (newSection < 0 || newSection >= sectionList.length) {
      // If the lesson was already completed before, pressing "complete" (next on last section)
      // should show the completed-review page instead of popping back immediately.
      if (newSection >= sectionList.length && alreadyDoneLesson) {
        emit(LessonDetailCompleted(showPopupShare: showQuizLesson == false));
        return;
      }
      if (Navigator.canPop(context)) {
        if (smartGoal?.id != null) {
          await HomeClient().completeSmartGoal(
              DateTime.now(), smartGoal!.id, 1, ScheduleType.lesson.typeIndex);
        }
        Navigator.pop(context, 1);
      }
      return;
    }

    // Match next-button rule: cannot jump forward from the section picker until current is complete.
    if (isFromList &&
        newSection > currentSection &&
        currentSectionDetail?.isComplete != true) {
      return;
    }

    currentSection = newSection;
    // A finished lesson stays at 100 while browsing its sections. (The
    // rounding below is wrong for lessons in progress, but fixing it changes
    // completePercent sent to the server; that waits for the backend.)
    percentComplete = _completedOnOpen
        ? 100
        : ((currentSection + 1) / sectionList.length).round() * 100;

    // Clear the video manager reference - the VideoWidget will create a new one
    // This prevents race conditions where the widget disposes the manager while we're trying to refresh it
    // The widget will detect the URL change through didUpdateWidget and recreate the video manager properly
    videoManager = null;

    audioManager?.refreshUrl(
      url: currentSectionDetail?.audioAddressLink,
    );

    sectionStatus = SectionStatusData(
      hasVideo: currentSectionDetail?.videoAddressLink?.isNotEmpty == true,
      hasAudio: currentSectionDetail?.audioAddressLink?.isNotEmpty == true,
      isQuizSection:
          currentSectionDetail?.type == Const.LESSON_SECTION_TYPE_QUIZ,
    );

    if (!isFromList) {
      checkSectionComplete();
    }

    emit(const LessonDetailSuccess(lessonBegin: true));
    emit(const LessonDetailInitial());
  }

  bool get isAllSectionCompleted {
    for (final section in sectionList) {
      if (section?.isComplete != true) {
        return false;
      }
    }
    return true;
  }

  bool get isOtherCompleted {
    for (int index = 0; index < sectionList.length; index++) {
      if (index == currentSection) continue;
      if (sectionList[index]?.isComplete != true) {
        return false;
      }
    }
    return true;
  }

  bool? get canComplete {
    //If all lesson were done before, not show complete button
    if (currentSection == (sectionList.length - 1)) {
      if (isAllSectionCompleted && sectionList.isNotEmpty == true) {
        return true;
      } else {
        return false;
      }
    }

    if (alreadyDoneLesson) return null;
    //   if (isAllSectionCompleted && sectionList.isNotEmpty == true) return true;
    // if (isOtherCompleted) return false;
    return null;
  }

  Future<void> initData(int? type, String lessonId) async {
    this.lessonId = lessonId;

    if (type == 3) {
      isQuizLesson = true;
    } else {
      await getSectionList();
    }

    for (int index = 0; index < sectionList.length; index++) {
      if (sectionList[index]?.isComplete == false) {
        currentSection = index;
        percentComplete =
            ((currentSection + 1) / sectionList.length * 100).round();
        break;
      }
    }
    // Every section already done: the loop above never sets a value, and the
    // default 0 reached the lesson list through onComplete (watching half a
    // video), which then showed a finished lesson as "not learnt".
    if (_completedOnOpen) percentComplete = 100;

    sectionStatus = SectionStatusData(
      hasVideo: currentSectionDetail?.videoAddressLink?.isNotEmpty == true,
      hasAudio: currentSectionDetail?.audioAddressLink?.isNotEmpty == true,
      isQuizSection:
          currentSectionDetail?.type == Const.LESSON_SECTION_TYPE_QUIZ,
    );

    // videoManager = VideoManager(
    //     url: currentSectionDetail?.videoAddressLink,
    //     placeHolder: path != null ? Image.file(File(path!)) : Container(),
    //     onExitFullScreen: () {},
    //     onCompleted: () {
    //       sectionStatus?.isVideoCompleted = true;
    //       checkSectionComplete();
    //     });

    audioManager = AudioManager(
        url: currentSectionDetail?.audioAddressLink,
        onCompleted: () {
          sectionStatus?.isAudioCompleted = true;
          checkSectionComplete();
        });
    checkSectionComplete();
  }

  Future<void> checkSectionComplete() async {
    // No section loaded (e.g. ListLessonSection failed / timed out): an empty
    // SectionStatusData looks "completed", which would post a completion with
    // a null section id.
    if (currentSectionDetail == null) return;
    if (!isQuizLesson &&
        sectionStatus?.isSectionCompleted == true &&
        currentSectionDetail?.isComplete != true &&
        state is! LessonDetailCompleted) {
      currentSectionDetail?.isComplete = true;
      await completeLearningCurrentSection();
    }
  }

  void setVideoManager(LessonVideoHandle manager) {
    videoManager = manager;
  }

  void complete() {
    sectionStatus?.isVideoCompleted = true;
    checkSectionComplete();
  }

  // Future<void> getThumbnail() async {
  //   if (currentSectionDetail!.videoAddressLink != null) {
  //     path = (await VideoThumbnail.thumbnailFile(
  //       video: currentSectionDetail!.videoAddressLink!,
  //       thumbnailPath: (await getTemporaryDirectory()).path,
  //       imageFormat: ImageFormat.PNG,
  //       maxHeight: 190,
  //       quality: 10,
  //     ));
  //   }
  // }

  Future<void> getSectionList() async {
    await Future.delayed(Duration.zero);
    emit(const LessonDetailLoading());
    final ApiResult<LessonSectionListResponse> apiResult =
        await repository.getListLessonSection(lessonId);
    apiResult.when(success: (LessonSectionListResponse response) {
      lessonDetail = response.data;
      sectionList = response.data?.lessonSections ?? [];
      featureImage = response.data?.image?.url;
      lessonDescription = response.data?.description;
      final String? currentAccountId = AppSettings.userInfo?.accountId;
      final reviews = response.data?.lessonReviews ?? const [];
      if (currentAccountId != null && currentAccountId.isNotEmpty) {
        review = reviews.cast<LessonSectionListResponseDataLessonReviews?>().firstWhere(
              (r) => r?.accountId == currentAccountId,
              orElse: () => null,
            );
      } else {
        review = null;
      }
      isEnabledRating = response.data?.isEnabledRating;
      alreadyDoneLesson = isAllSectionCompleted;

      emit(const LessonDetailSuccess(lessonBegin: true));
    }, failure: (NetworkExceptions error) {
      emit(LessonDetailFailure(NetworkExceptions.getErrorMessage(error)));
    });
    emit(const LessonDetailInitial());
  }

  Future<void> completeLearningCurrentSection() async {
    await Future.delayed(Duration.zero);
    emit(const LessonDetailLoading());
    print("percentComplete: ===================>" + percentComplete.toString());
    final ApiResult<CommonResponse> apiResult =
        await repository.setCompletedLessonAccount(
      UpdateLessonSectionRequest(
          lessonId: lessonId,
          type: currentSectionDetail?.type,
          lessonSectionId: currentSectionDetail?.id,
          completePercent: percentComplete),
    );
    apiResult.when(success: (CommonResponse response) {
      if (response.meta?.success == true) {
        currentSectionDetail?.isComplete = true;
      }
      emit(const LessonDetailSuccess());
    }, failure: (NetworkExceptions error) {
      emit(LessonDetailFailure(NetworkExceptions.getErrorMessage(error)));
      currentSectionDetail?.isComplete = true;
    });
    emit(const LessonDetailInitial());
  }

  Future<String?> sendLessonFeedback({
    required int rating,
    required String note,
  }) async {
    final SendFeedbackCourseRequest request = SendFeedbackCourseRequest(
      lessonId: lessonId,
      rating: rating,
      note: note,
    );
    final ApiResult<CommonResponse> apiResult =
        await repository.sendFeedbackCourse(lessonId, request);
    return apiResult.when(
      success: (_) {
        // Keep local lessonReviews in sync so UI can display per-lesson review
        // without relying on transient widget state.
        final String? currentAccountId = AppSettings.userInfo?.accountId;
        final LessonSectionListResponseDataLessonReviews updated =
            LessonSectionListResponseDataLessonReviews(
          lessonId: lessonId,
          accountId: currentAccountId,
          rating: rating,
          note: note,
        );
        review = updated;
        final List<LessonSectionListResponseDataLessonReviews?> existing =
            List<LessonSectionListResponseDataLessonReviews?>.from(
                lessonDetail?.lessonReviews ?? const []);
        final int idx = existing.indexWhere(
            (r) => r?.accountId != null && r?.accountId == currentAccountId);
        if (idx >= 0) {
          existing[idx] = updated;
        } else {
          existing.insert(0, updated);
        }
        lessonDetail?.lessonReviews = existing;
        return null;
      },
      failure: (NetworkExceptions error) =>
          NetworkExceptions.getErrorMessage(error),
    );
  }
}
