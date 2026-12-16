import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/request/update_lesson_section_request.dart';
import 'package:medical/src/model/response/common_response.dart';
import 'package:medical/src/model/response/lesson_section_list_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/lesson_detail_cubit.dart';

/// Fake for the two endpoints [LessonDetailCubit.initData] touches; every
/// other call fails without hitting the network.
class _FakeLessonRepository implements AppRepository {
  ApiResult<LessonSectionListResponse> sectionResult =
      const ApiResult.failure(error: NetworkExceptions.sendTimeout());

  final List<UpdateLessonSectionRequest> completeCalls = [];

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

void main() {
  late _FakeLessonRepository repo;
  late LessonDetailCubit cubit;

  setUp(() {
    repo = _FakeLessonRepository();
    cubit = LessonDetailCubit(repo);
  });

  tearDown(() => cubit.close());

  test('no completion is posted when the section list fails to load',
      () async {
    await cubit.initData(1, 'lesson-id');
    await cubit.checkSectionComplete();
    cubit.complete(); // e.g. a late video callback
    await Future<void>.delayed(Duration.zero);

    expect(repo.completeCalls, isEmpty);
  });

  test('no completion is posted for a lesson with no sections', () async {
    repo.sectionResult = ApiResult.success(
      data: LessonSectionListResponse.fromJson({
        'meta': {'success': true},
        'data': {'lessonSections': <dynamic>[]},
      }),
    );

    await cubit.initData(1, 'lesson-id');
    await Future<void>.delayed(Duration.zero);

    expect(repo.completeCalls, isEmpty);
  });
}
