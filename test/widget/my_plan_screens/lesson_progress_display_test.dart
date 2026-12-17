@Tags(['regression'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/request/update_lesson_section_request.dart';
import 'package:medical/src/model/response/common_response.dart';
import 'package:medical/src/model/response/lesson_section_list_response.dart';
import 'package:medical/src/model/response/my_lesson_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/lesson_detail_cubit.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_tab/lesson_tab.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/my_plan.dart';

// E1: a finished lesson showed "not learnt" in the Library after reopening it
// and watching half a video. initData() left percentComplete at 0 when every
// section was already done, the video callback passed that 0 to onComplete,
// and updateStatusLesson() turned 0 into LESSON_NOT_LEARN in every list.

class _FakeRepo implements AppRepository {
  ApiResult<LessonSectionListResponse> sectionResult =
      const ApiResult.failure(error: NetworkExceptions.sendTimeout());
  final completeCalls = <UpdateLessonSectionRequest>[];

  @override
  Future<ApiResult<LessonSectionListResponse>> getListLessonSection(
          String lessonId) async =>
      sectionResult;

  @override
  Future<ApiResult<CommonResponse>> setCompletedLessonAccount(
      UpdateLessonSectionRequest request) async {
    completeCalls.add(request);
    return const ApiResult.failure(error: NetworkExceptions.badRequest());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<ApiResult<Never>>.value(
        const ApiResult<Never>.failure(
            error: NetworkExceptions.notFound('not faked')),
      );
}

ApiResult<LessonSectionListResponse> _sections(List<bool> done) =>
    ApiResult.success(
      data: LessonSectionListResponse.fromJson({
        'meta': {'success': true},
        'data': {
          'lessonSections': [
            for (var i = 0; i < done.length; i++)
              {'id': 's$i', 'type': 1, 'isComplete': done[i]},
          ],
        },
      }),
    );

void main() {
  group('LessonDetailCubit percentComplete', () {
    late _FakeRepo repo;
    late LessonDetailCubit cubit;

    setUp(() {
      repo = _FakeRepo();
      cubit = LessonDetailCubit(repo);
    });

    tearDown(() => cubit.close());

    test('finished lesson: 100 on open and while browsing sections',
        () async {
      repo.sectionResult = _sections([true, true, true]);

      await cubit.initData(1, 'lesson');
      expect(cubit.percentComplete, 100);

      cubit.currentSection = 1;
      // onChangeSection needs a BuildContext only for its pop branch.
      cubit.onChangeSection(_NoContext(), 0, isFromList: true);
      expect(cubit.percentComplete, 100);
      cubit.onChangeSection(_NoContext(), 2);
      expect(cubit.percentComplete, 100);

      await Future<void>.delayed(Duration.zero);
      expect(repo.completeCalls, isEmpty);
    });

    test('lesson in progress: unchanged (first unfinished section)',
        () async {
      repo.sectionResult = _sections([true, false, false]);

      await cubit.initData(1, 'lesson');

      expect(cubit.percentComplete, 67);
    });

    test('failed load: not treated as finished', () async {
      await cubit.initData(1, 'lesson');

      expect(cubit.percentComplete, 0);
    });
  });

  group('LessonTabCubit.updateStatusLesson', () {
    late _FakeRepo repo;
    late LessonTabCubit cubit;

    setUp(() {
      repo = _FakeRepo();
      cubit = LessonTabCubit(repo, MyPlanCubit(repo, 0));
    });

    tearDown(() => cubit.close());

    LessonSectionListResponseData learnt() => LessonSectionListResponseData(
        id: 'l1', learningStatus: Const.LESSON_LEARNT, percentComplete: 100);

    test('a lower percent does not demote a learnt lesson in any list',
        () async {
      final main = MyLessonResponseData(
          id: 'l1', learningStatus: Const.LESSON_LEARNT, percentComplete: 100);
      cubit.lessonsListRoadmap = [main];
      final forYou = learnt();
      final recommended = learnt();
      cubit.forYouLessons = [forYou];
      cubit.recommendationLessons = [recommended];

      await cubit.updateStatusLesson(lessonId: 'l1', percentComplete: 0);

      for (final status in [
        main.learningStatus,
        forYou.learningStatus,
        recommended.learningStatus,
      ]) {
        expect(status, Const.LESSON_LEARNT);
      }
      expect(main.percentComplete, 100);
    });

    test('a lesson not learnt yet still gets its new status', () async {
      final forYou = LessonSectionListResponseData(
          id: 'l1', learningStatus: Const.LESSON_NOT_LEARN, percentComplete: 0);
      cubit.forYouLessons = [forYou];

      await cubit.updateStatusLesson(lessonId: 'l1', percentComplete: 100);

      expect(forYou.learningStatus, Const.LESSON_LEARNT);
    });
  });
}

/// onChangeSection only reads the context on its "leave the lesson" branch,
/// which these tests never reach.
class _NoContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
