import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/model/ai_recommendation_result.dart';
import 'package:medical/src/model/repository/weight_repository.dart';
import 'package:medical/src/model/response/bmi_get_weight_lessons_response.dart';
import 'package:medical/src/model/response/bmi_get_weight_list_response.dart';
import 'package:medical/src/model/response/bmi_statistical_response.dart';
import 'package:medical/src/model/response/bmi_waist_statistical_response.dart';
import 'package:medical/src/model/response/bmi_weight_statistical_response.dart';
import 'package:medical/src/model/response/get_weight_threshold_response.dart';
import 'package:medical/src/repo/user/user_client.dart';
import 'package:medical/src/service/resource.dart';
import 'package:medical/src/utils/app_storages.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/Bmi/bloc/bmi_event.dart';
import 'package:medical/src/widget/Bmi/bloc/bmi_state.dart';
import 'package:medical/src/widget/Bmi/enum.dart';
import 'package:medical/src/widget/Bmi/models/weight_instruction_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BmiBloc extends Bloc<BmiEvent, BmiState> {
  BmiBloc(WeightRepository repository)
      : _weightRepository = repository,
        super(BmiGetInstructionState(Resource.loading())) {
    on<BmiInstructionFetchingEvent>(_onGetInstruction);
    on<BmiGetWeightThresholdEvent>(_onThresholdFetched);
    on<BmiDataChangeEvent>(_onDataChanged);
    on<BmiGetWeightStatisticalEvent>(_onFetchWeightStatistical);
    on<BmiGetWaistStatisticalEvent>(_onFetchWaistStatistical);
    on<BmiGetBmiStatisticalEvent>(_onFetchBmiStatistical);
    on<BmiCheckStatisticalDataExistedEvent>(
        _onCheckWeightStatisticalDataExisted);
    on<BmiGetWeightLessonsEvent>(_onFetchWeightLessons);
    on<BmiGetWeightRecordsEvent>(_onFetchWeightRecords);
    on<BmiGetAIAnalysicEvent>(_onGetAIAnalysis);
    on<BmiGetAIIndexAnalysicEvent>(_onGetAIIndexAnalysis);
    on<BmiUpdateWeightGoalEvent>(_onUpdateWeightGoal);

    SharedPreferences.getInstance().then((value) => preferences = value);
    AppStorages.getHealthAppPermission().then(
      (value) => _hasHealthAppPermission = value ?? false,
    );
  }

  final WeightRepository _weightRepository;
  late SharedPreferences preferences;

  // data
  List<WeightThreshold> _weightThreshold = [];
  List<WeightThreshold> get weightThreshold => _weightThreshold;

  List<WeightInstructionModel> _weightInstructions = [];
  List<WeightInstructionModel> get weightInstructions => _weightInstructions;

  List<BmiWeightLesson> _lessons = [];
  List<BmiWeightLesson> get lessons => _lessons;

  List<BmiWeightLesson> _lessonsSupport = [];
  List<BmiWeightLesson> get lessonsSupport => _lessonsSupport;

  // BmiGetWeightListResponse? _historicalWeightResponse;
  List<BmiGetWeightRecord> _historicalWeightList = [];
  int _currentPage = 1;
  bool _hasMorePages = true;
  bool _isLoadingMore = false;
  int _currentPageSize = 500; // Track current page size for pagination

  late DateTime _currentTime;

  BmiGetWeightRecord? _selectedPointChart;
  int? _selectedIndexPointChart;

  BmiDateFilterType _periodType = BmiDateFilterType.aMonth;
  BmiDateFilterType get periodType => _periodType;
  BmiDateFilterType? _previousPeriodType;

  BmiWeightStatistical? _weightStatistical;
  BmiStatistical? _bmiStatistical;
  BmiWaistStatistical? _bmiWaistStatistical;

  AiRecommendationResult? _aiAnalysicTrend;
  AiRecommendationResult? _aiAnalysicWeightRecord;

  bool _hasInputedWaist = false;
  bool get hasInputedWaist => _hasInputedWaist;

  // getter & setter
  double get highestWeight => _weightStatistical?.highest ?? 0;
  double get lowestWeight => _weightStatistical?.lowest ?? 0;

  double getHighestOfChart(double margin) {
    if (weightGoal == null) return highestWeight + margin;
    if (highestWeight + margin < weightGoal!) {
      return weightGoal! + margin;
    } else {
      return highestWeight + margin;
    }
  }

  double getLowestOfChart(double margin) {
    if (weightGoal == null) return lowestWeight - margin;
    if (lowestWeight - margin > weightGoal!) {
      return weightGoal! - margin;
    } else {
      return lowestWeight - margin;
    }
  }

  double? get avgBmi => _bmiStatistical?.value;
  double? get highestBmi {
    return bmiStatistical?.valueMax;
    // if (height != null && height! > 0) {
    //   double result = highestWeight / pow(height! / 100, 2);
    //   return double.parse(result.toStringAsFixed(1));
    // }
    // return null;
  }

  double? get lowestBmi {
    return bmiStatistical?.valueMin;
    // if (height != null && height! > 0) {
    //   double result = lowestWeight / pow(height! / 100, 2);
    //   return double.parse(result.toStringAsFixed(1));
    // }
    // return null;
  }

  BmiWeightStatistical? get weightStatistical => _weightStatistical;
  BmiStatistical? get bmiStatistical => _bmiStatistical;
  BmiWaistStatistical? get bmiWaistStatistical => _bmiWaistStatistical;

  List<BmiGetWeightRecord> get historicalWeightList => _historicalWeightList;

  AiRecommendationResult? get aiAnalysicTrend => _aiAnalysicTrend;
  AiRecommendationResult? get aiAnalysicWeightRecord => _aiAnalysicWeightRecord;

  double? get height => AppSettings.userInfo?.height;
  set height(double? value) {
    add(BmiDataChangeEvent(BmiDataChangeEvent.heightChanged, value));
  }

  double? get weightGoal {
    if (AppSettings.userInfo?.goalWeight == null ||
        AppSettings.userInfo?.goalWeight == 0) {
      return null;
    }
    return AppSettings.userInfo!.goalWeight!;
  }

  set weightGoal(double? value) {
    AppSettings.userInfo = AppSettings.userInfo?.copyWith(goalWeight: value);
    add(BmiDataChangeEvent(BmiDataChangeEvent.weightGoalChanged, value));
  }

  bool? get hasNewData {
    try {
      return preferences.getBool(Const.hasNewWeightRecordInFirst);
    } on Error catch (e) {
      // Handle LateInitializationError - preferences not initialized yet
      if (e.toString().contains('has not been initialized')) {
        return null;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  set hasNewData(bool? value) {
    if (value == null) return;
    try {
      if ((hasNewData == null && value == true) ||
          (hasNewData == true && value == false)) {
        preferences.setBool(Const.hasNewWeightRecordInFirst, value);
        add(BmiDataChangeEvent(BmiDataChangeEvent.hasDataChanged, value));
      }
    } on Error {
      // Handle LateInitializationError - preferences not initialized yet
      // Silently ignore if preferences not ready
    } catch (_) {
      // Ignore other errors
    }
  }

  late bool _hasHealthAppPermission;
  bool get hasHealthAppPermission => _hasHealthAppPermission;

  bool _hasStatisticalData = false;
  bool get hasStatisticalData {
    try {
      return preferences.getBool(Const.hasWeightRecord) ?? false;
    } on Error catch (e) {
      // Handle LateInitializationError or other errors
      // preferences not initialized yet, return cached value or false
      if (e.toString().contains('has not been initialized')) {
        return _hasStatisticalData;
      }
      return false;
    } catch (e) {
      // Other exceptions, return false as fallback
      return false;
    }
  }

  BmiGetWeightRecord? get selectedPointChart => _selectedPointChart;
  int? get selectedIndexPointChart => _selectedIndexPointChart;
  bool get isLastSelectedPoint => _selectedIndexPointChart == 0;

  bool _hasModifiedData = false;
  bool get hasModifiedData => _hasModifiedData;
  set hasModifiedData(bool value) => _hasModifiedData = value;

  bool get canNextPoint =>
      _selectedPointChart != null &&
      _selectedIndexPointChart != null &&
      _selectedIndexPointChart! > 0;
  bool get canPreviousPoint =>
      _selectedPointChart != null &&
      _selectedIndexPointChart != null &&
      _selectedIndexPointChart! < _historicalWeightList.length - 1;

  void _onGetInstruction(
    BmiInstructionFetchingEvent event,
    Emitter<BmiState> emit,
  ) async {
    try {
      emit(BmiGetInstructionState(Resource.loading()));
      final String raw =
          await rootBundle.loadString('assets/dummy/bmi_instruction.json');

      final result = (jsonDecode(raw)["data"] as List)
          .map((e) => WeightInstructionModel.fromJson(e))
          .toList();

      _weightInstructions = result;
      emit(BmiGetInstructionState(Resource.success(result)));
    } catch (e) {
      emit(BmiGetInstructionState(Resource.error(e)));
    }
  }

  void _onThresholdFetched(
    BmiGetWeightThresholdEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetWeightThresholdState(Resource.loading()));
    final response = await _weightRepository.getWeightThreshold(
        // date: _currentTime.millisecondsSinceEpoch,
        // height: height,
        );

    response.when(
      success: (data) {
        _weightThreshold = data;
        emit(BmiGetWeightThresholdState(Resource.success(data)));
      },
      failure: (e) {
        emit(BmiGetWeightThresholdState(Resource.error(e)));
      },
    );
  }

  void _onDataChanged(
    BmiDataChangeEvent event,
    Emitter<BmiState> emit,
  ) {
    emit(BmiDataChangedState(event.event, event.data));
  }

  void _onGetAIAnalysis(
    BmiGetAIAnalysicEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetAIAnalysicState(Resource.loading()));
    // final String raw =
    //     await rootBundle.loadString('assets/dummy/weight_statistical.json');

    // final result = BmiWeightStatistical.fromJson(jsonDecode(raw)["data"]);
    // emit(BmiGetWeightStatisticalState(Resource.success(result)));
    // _weightStatistical = result;
    // return;

    final response = await _weightRepository.analyzeWeightTrend(
        currentTime: _currentTime.millisecondsSinceEpoch,
        periodFilterType: _periodType.requestValue,
        page: 1);

    response.when(
        success: (data) {
          _aiAnalysicTrend = data;
          emit(BmiGetAIAnalysicState(Resource.success(data)));
        },
        failure: (error) {
          // Keep the failure (not the previous period's analysis) so the AI
          // section says why: "Không có kết nối mạng" / "Hệ thống đang gặp
          // sự cố".
          _aiAnalysicTrend = AiRecommendationResult.failure(error);
          emit(BmiGetAIAnalysicState(Resource.error(error)));
        });
  }

  void _onGetAIIndexAnalysis(
    BmiGetAIIndexAnalysicEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetAIIndexAnalysicState(Resource.loading()));
    // final String raw =
    //     await rootBundle.loadString('assets/dummy/weight_statistical.json');

    // final result = BmiWeightStatistical.fromJson(jsonDecode(raw)["data"]);
    // emit(BmiGetWeightStatisticalState(Resource.success(result)));
    // _weightStatistical = result;
    // return;

    final response = await _weightRepository.analyzeWeightIndex(event.recordId);

    response.when(
        success: (data) {
          _aiAnalysicWeightRecord = data;
          emit(BmiGetAIIndexAnalysicState(Resource.success(data)));
        },
        failure: (error) =>
            emit(BmiGetAIIndexAnalysicState(Resource.error(error))));
  }

  void _onCheckWeightStatisticalDataExisted(
    BmiCheckStatisticalDataExistedEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiCheckStatisticalDataExistedState(Resource.loading()));

    final response = await _weightRepository.getWeightStatisticalData(
      currentTime: _currentTime.millisecondsSinceEpoch,
      periodFilterType: 5,
      page: 1,
    );

    response.when(
        success: (data) {
          bool hasData = data.trendItems?.isNotEmpty ?? false;
          _hasStatisticalData = hasData;
          preferences.setBool(Const.hasWeightRecord, hasData);
          emit(BmiCheckStatisticalDataExistedState(Resource.success(hasData)));
        },
        failure: (error) =>
            emit(BmiCheckStatisticalDataExistedState(Resource.error(error))));
  }

  void _onFetchWeightStatistical(
    BmiGetWeightStatisticalEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetWeightStatisticalState(Resource.loading()));
    // final String raw =
    //     await rootBundle.loadString('assets/dummy/weight_statistical.json');

    // final result = BmiWeightStatistical.fromJson(jsonDecode(raw)["data"]);
    // emit(BmiGetWeightStatisticalState(Resource.success(result)));
    // _weightStatistical = result;
    // return;

    final response = await _weightRepository.getWeightStatisticalData(
      currentTime: _currentTime.millisecondsSinceEpoch,
      periodFilterType: _periodType.requestValue,
      page: 1,
    );

    response.when(
        success: (data) {
          _weightStatistical = data;
          if (data.trendItems?.isNotEmpty ?? false) {
            // _selectedPointChart = DateTime.fromMillisecondsSinceEpoch(
            //     data.trendItems!.first.date! * 1000);
            preferences.setBool(Const.hasWeightRecord, true);
            add(BmiGetBmiStatisticalEvent());
          }
          emit(BmiGetWeightStatisticalState(Resource.success(data)));
        },
        failure: (error) =>
            emit(BmiGetWeightStatisticalState(Resource.error(error))));
  }

  void _onFetchWaistStatistical(
    BmiGetWaistStatisticalEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetWaistStatisticalState(Resource.loading()));
    // final String raw =
    //     await rootBundle.loadString('assets/dummy/waist_statistical.json');

    // final result = BmiWaistStatistical.fromJson(jsonDecode(raw)["data"]);
    // emit(BmiGetWaistStatisticalState(Resource.success(result)));
    // _bmiWaistStatistical = result;
    // return;

    final response = await _weightRepository.getWaistStatisticalData(
        currentTime: _currentTime.millisecondsSinceEpoch,
        periodFilterType: _periodType.requestValue,
        page: 1);

    response.when(
        success: (data) async {
          _bmiWaistStatistical = data;
          emit(BmiGetWaistStatisticalState(Resource.success(data)));

          if ((data.trendItems?.isNotEmpty ?? false) &&
              [
                BmiDateFilterType.aMonth,
                BmiDateFilterType.threeMonths,
              ].contains(_periodType)) {
            SharedPreferences preferences =
                await SharedPreferences.getInstance();
            preferences.setBool(Const.hasInputedWaist, true);
          }
        },
        failure: (error) =>
            emit(BmiGetWaistStatisticalState(Resource.error(error))));
  }

  void _onFetchBmiStatistical(
    BmiGetBmiStatisticalEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetBmiStatisticalState(Resource.loading()));
    // final String raw =
    //     await rootBundle.loadString('assets/dummy/bmi_statistical.json');

    // final result = BmiStatistical.fromJson(jsonDecode(raw)["data"]);
    // emit(BmiGetBmiStatisticalState(Resource.success(result)));
    // _bmiStatistical = result;
    // return;

    final response = await _weightRepository.getBmiStatisticalData(
        currentTime: _currentTime.millisecondsSinceEpoch,
        periodFilterType: _periodType.requestValue,
        page: 1);

    response.when(
        success: (data) {
          _bmiStatistical = data;
          emit(BmiGetBmiStatisticalState(Resource.success(data)));
        },
        failure: (error) =>
            emit(BmiGetBmiStatisticalState(Resource.error(error))));
  }

  void _onFetchWeightLessons(
    BmiGetWeightLessonsEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiGetWeightLessonsState(Resource.loading()));

    // Fetch both lists in parallel, then emit a single state: emitting per
    // response let one call's error/success overwrite the other's.
    final results = await Future.wait([
      _weightRepository.getWeightLessons(),
      _weightRepository.getWeightLessonsSupport(),
    ]);

    dynamic firstError;
    var anySuccess = false;
    results[0].when(
      success: (data) {
        _lessons = data;
        anySuccess = true;
      },
      failure: (error) => firstError ??= error,
    );
    results[1].when(
      success: (data) {
        _lessonsSupport = data;
        anySuccess = true;
      },
      failure: (error) => firstError ??= error,
    );

    // Each section reads its own list from the bloc, so one failed call
    // only hides that section; report an error only when both fail.
    emit(BmiGetWeightLessonsState(anySuccess
        ? Resource.success(_lessons)
        : Resource.error(firstError)));
  }

  void _onFetchWeightRecords(
    BmiGetWeightRecordsEvent event,
    Emitter<BmiState> emit,
  ) async {
    final page = event.page ?? 1;
    final isLoadMore = page > 1;

    if (isLoadMore) {
      if (_isLoadingMore || !_hasMorePages) {
        return;
      }
      _isLoadingMore = true;
    } else {
      emit(BmiGetWeightIndexListState(Resource.loading()));
      _currentPage = 1;
      _hasMorePages = true;
    }

    // final String raw =
    //     await rootBundle.loadString('assets/dummy/weight_list.json');

    // final result = (jsonDecode(raw)["data"] as List)
    //     .map((e) => BmiGetWeightRecord.fromJson(e))
    //     .toList();
    // // emit(BmiGetWeightIndexListState(Resource.success(result)));
    // _historicalWeightList = result;
    // return;

    final pageSize = event.size ?? _currentPageSize;
    if (!isLoadMore) {
      _currentPageSize = pageSize; // Store page size for load more operations
    }

    final response = await _weightRepository.getWeightIndexList(
      currentTime: _currentTime.millisecondsSinceEpoch,
      periodFilterType: _periodType.requestValue,
      page: page,
      size: pageSize,
    );
    response.when(success: (data) {
      if (isLoadMore) {
        // Append new data when loading more
        _historicalWeightList.addAll(data.data ?? []);
      } else {
        // Replace data when refreshing or initial load
        _historicalWeightList = data.data ?? [];
      }

      // Update pagination state
      _currentPage = page;
      _hasMorePages = data.meta?.canNext ?? false;
      _isLoadingMore = false;

      if (_selectedPointChart == null ||
          !_historicalWeightList.contains(_selectedPointChart)) {
        _selectedPointChart = _historicalWeightList.firstOrNull;
        _selectedIndexPointChart = 0;
      }

      emit(BmiGetWeightIndexListState(Resource.success(data)));
    }, failure: (error) {
      _isLoadingMore = false;
      emit(BmiGetWeightIndexListState(Resource.error(error)));
    });
  }

  void _onUpdateWeightGoal(
    BmiUpdateWeightGoalEvent event,
    Emitter<BmiState> emit,
  ) async {
    emit(BmiUpdatedWeightGoalState(Resource.loading()));

    try {
      var currentGoal = await UserClient().fetchGoalInfo();
      final result = await UserClient().updateGoalInfo(currentGoal!.copyWith(
        goalWeight: event.weightGoal,
      ));

      emit(BmiUpdatedWeightGoalState(Resource.success(result)));
    } catch (err) {
      emit(BmiUpdatedWeightGoalState(Resource.error(err)));
    }
  }

  // public func
  void init({BmiDateFilterType period = BmiDateFilterType.aMonth}) {
    _currentTime = DateTime.now();
    _periodType = period;

    add(const BmiGetWeightThresholdEvent());
    add(const BmiInstructionFetchingEvent());
    add(const BmiGetWeightLessonsEvent());

    add(const BmiGetWeightStatisticalEvent());
    add(const BmiGetWaistStatisticalEvent());

    add(const BmiGetWeightRecordsEvent(page: 1, size: 500));

    Future.delayed(Duration(milliseconds: 1000)).then((value) {
      add(const BmiGetAIAnalysicEvent());
      _hasInputedWaist = preferences.getBool(Const.hasInputedWaist) ?? false;
    });
  }

  void refresh() {
    add(BmiGetWeightStatisticalEvent());
    add(BmiGetWaistStatisticalEvent());
    // add(const BmiCheckStatisticalDataExistedEvent());

    Future.delayed(Duration(milliseconds: 1000)).then((value) {
      add(BmiGetAIAnalysicEvent());
      _hasInputedWaist = preferences.getBool(Const.hasInputedWaist) ?? false;
    });
  }

  // void checkRecordExistedWithEmit() {
  //   add(const BmiCheckStatisticalDataExistedEvent());
  // }

  void changePeriodTime(BmiDateFilterType period,
      {required bool isStatisticalView}) {
    if (period == _periodType) return;
    _periodType = period;
    if (isStatisticalView) {
      add(BmiGetBmiStatisticalEvent());
      // add(BmiGetWeightStatisticalEvent());
      // add(BmiGetWaistStatisticalEvent());
      add(const BmiGetWeightRecordsEvent(page: 1, size: 500));
      add(BmiGetAIAnalysicEvent());
    } else {
      //load detail
      add(const BmiGetWeightRecordsEvent(page: 1, size: 10));
    }
  }

  void savePeriodTypeForStatisticalView() {
    _previousPeriodType = _periodType;
  }

  void restorePeriodTypeAndRefetch() {
    if (_previousPeriodType != null && _previousPeriodType != _periodType) {
      changePeriodTime(_previousPeriodType!, isStatisticalView: true);
      _previousPeriodType = null;
    }
  }

  void fetchHistoricalWeight() {
    add(const BmiGetWeightRecordsEvent(page: 1, size: 10));
  }

  void loadMoreHistoricalWeight() {
    if (!_isLoadingMore && _hasMorePages) {
      add(BmiGetWeightRecordsEvent(
          page: _currentPage + 1, size: _currentPageSize));
    }
  }

  bool get hasMoreHistoricalWeight => _hasMorePages;
  bool get isLoadingMoreHistoricalWeight => _isLoadingMore;

  void getAIAnalysicWeightRecord(String recordId) {
    add(BmiGetAIIndexAnalysicEvent(recordId));
  }

  void selectPointChart(int index) {
    var point = _historicalWeightList.elementAtOrNull(index);
    if (point == null) return;

    _selectedPointChart = point;
    _selectedIndexPointChart = index;
    add(BmiDataChangeEvent(
      BmiDataChangeEvent.selectedPointChanged,
      _selectedPointChart,
    ));
  }

  void backToPreviousPoint() {
    if (_selectedIndexPointChart == null) {
      return;
    }
    selectPointChart(_selectedIndexPointChart! + 1);
  }

  void goToNextPoint() {
    if (_selectedIndexPointChart == null || _selectedIndexPointChart! <= 0) {
      return;
    }
    selectPointChart(_selectedIndexPointChart! - 1);
  }

  void clearPoint() {
    _selectedIndexPointChart = null;
    _selectedPointChart = null;
  }

  Map<DateTime, List<BmiGetWeightRecord>> getGroupedWeightRecords() {
    Map<DateTime, List<BmiGetWeightRecord>> result = {};

    for (var item in _historicalWeightList) {
      final time = DateTime.fromMillisecondsSinceEpoch(item.date! * 1000);
      final DateTime date = DateTime(time.year, time.month, time.day);

      result.update(
        date,
        (value) => [...value, item], // Add to existing list
        ifAbsent: () => [item], // Create new list
      );
    }

    return result;
  }

  Future<void> updateGoalWeight({double? goal}) async {
    // add(BmiUpdateWeightGoalEvent(goal));
    weightGoal = goal;
  }

  String? getImageUrl(String? imgId) {
    if (imgId == null) {
      return null;
    } else if (Const.ENVIRONMENT_DEFAULT == 'product') {
      return Uri.https(Const.DOMAIN, 'App/Image/$imgId').toString();
    } else if (Const.ENVIRONMENT_DEFAULT == 'staging') {
      return Uri.https(Const.DOMAIN_STAGING, 'App/Image/$imgId').toString();
    } else {
      return Uri.https(Const.DOMAIN_DEV, 'App/Image/$imgId').toString();
    }
  }
}
