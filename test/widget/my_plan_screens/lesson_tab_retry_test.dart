import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/request/lesson_filter_request.dart';
import 'package:medical/src/model/response/lesson_section_list_response.dart';
import 'package:medical/src/model/response/my_lesson_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_tab/lesson_tab.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/my_plan.dart';

const _timeout =
    ApiResult<Never>.failure(error: NetworkExceptions.sendTimeout());

/// Answers each call with the next queued result (a timeout when the queue
/// is empty); `hold*` parks calls so a test can keep a load in flight.
class _FakeRepo implements AppRepository {
  final lessonResults = <ApiResult<MyLessonResponse>>[];
  final forYouResults = <ApiResult<List<LessonSectionListResponseData>>>[];
  final moduleTypeResults = <ApiResult<List<LessonSectionListResponseData>>>[];
  Completer<void>? holdLessons;

  int lessonCalls = 0;
  int forYouCalls = 0;
  int moduleTypeCalls = 0;

  @override
  Future<ApiResult<MyLessonResponse>> getLessonsList(
      LessonFilterRequest request) async {
    lessonCalls++;
    await holdLessons?.future;
    return lessonResults.isEmpty ? _timeout : lessonResults.removeAt(0);
  }

  @override
  Future<ApiResult<List<LessonSectionListResponseData>>>
      getRecommendedLessons() async {
    forYouCalls++;
    return forYouResults.isEmpty ? _timeout : forYouResults.removeAt(0);
  }

  @override
  Future<ApiResult<List<LessonSectionListResponseData>>> getLessonModuleType(
      int type) async {
    moduleTypeCalls++;
    return moduleTypeResults.isEmpty ? _timeout : moduleTypeResults.removeAt(0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

ApiResult<MyLessonResponse> _lessons(int count) => ApiResult.success(
        data: MyLessonResponse(data: [
      for (var i = 0; i < count; i++)
        MyLessonResponseData(id: 'l$i', name: 'Lesson $i', module: 'M'),
    ]));

ApiResult<List<LessonSectionListResponseData>> _sections(int count) =>
    ApiResult.success(data: [
      for (var i = 0; i < count; i++)
        LessonSectionListResponseData(id: 's$i', name: 'Section $i'),
    ]);

void main() {
  late _FakeRepo repo;
  late LessonTabCubit cubit;

  setUp(() {
    repo = _FakeRepo();
    cubit = LessonTabCubit(repo, MyPlanCubit(repo, 0));
  });

  tearDown(() => cubit.close());

  /// Same three loads the Library page starts on open.
  Future<void> firstLoad() => Future.wait([
        cubit.getInitData(),
        cubit.getForYouLessons(),
        cubit.getRecommendationLessons(type: 0),
      ]);

  test('failed sections reload when coming back from a lesson', () async {
    await firstLoad(); // every request times out
    expect(cubit.lessonsLoadFailed, isTrue);
    expect(cubit.forYouLessons, isNull);
    expect(cubit.hasRecommendationError, isTrue);

    repo.lessonResults.add(_lessons(3));
    repo.forYouResults.add(_sections(2));
    repo.moduleTypeResults.add(_sections(4));
    await cubit.retryFailedSections();

    expect(repo.lessonCalls, 2);
    expect(repo.forYouCalls, 2);
    expect(repo.moduleTypeCalls, 2);
    expect(cubit.lessonsLoadFailed, isFalse);
    expect(cubit.lessonsList, hasLength(3));
    expect(cubit.forYouLessons, hasLength(2));
    expect(cubit.recommendationLessons, hasLength(4));
    expect(cubit.hasRecommendationError, isFalse);
  });

  test('only the failed section is requested again', () async {
    repo.lessonResults.add(_lessons(3));
    repo.forYouResults.add(_sections(2));
    // recommendations time out
    await firstLoad();

    await cubit.retryFailedSections();

    expect(repo.lessonCalls, 1);
    expect(repo.forYouCalls, 1);
    expect(repo.moduleTypeCalls, 2);
  });

  test('nothing is requested when everything loaded', () async {
    repo.lessonResults.add(_lessons(3));
    repo.forYouResults.add(_sections(2));
    repo.moduleTypeResults.add(_sections(4));
    await firstLoad();

    await cubit.retryFailedSections();

    expect(repo.lessonCalls, 1);
    expect(repo.forYouCalls, 1);
    expect(repo.moduleTypeCalls, 1);
  });

  test('a list load still in flight is not requested twice', () async {
    repo.holdLessons = Completer<void>();
    unawaited(cubit.getInitData());
    await pumpEventQueue();
    expect(cubit.isLessonsLoading, isTrue);

    repo.forYouResults.add(_sections(1));
    repo.moduleTypeResults.add(_sections(1));
    await cubit.retryFailedSections();
    expect(repo.lessonCalls, 1);

    repo.lessonResults.add(_lessons(2));
    repo.holdLessons!.complete();
    await pumpEventQueue();
    expect(cubit.lessonsList, hasLength(2));
  });

  test('a failed retry shows the failure again', () async {
    await firstLoad();
    await cubit.retryFailedSections(); // times out again
    expect(cubit.lessonsLoadFailed, isTrue);
    expect(cubit.isLessonsLoading, isFalse);
  });
}
