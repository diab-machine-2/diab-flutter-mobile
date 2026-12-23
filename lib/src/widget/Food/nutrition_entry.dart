import 'package:medical/src/modal/home/last_reading.dart';
import 'package:medical/src/repo/food/food_client.dart';
import 'package:medical/src/utils/navigator_name.dart';

/// Which screen "Dinh dưỡng" opens from Home, decided before navigating so
/// the dashboard never appears just to be replaced by the intro.
class NutritionEntry {
  const NutritionEntry(this.route, [this.args]);

  final String route;
  final Map<String, dynamic>? args;

  /// Route argument: periodFilterType the dashboard opens on.
  static const String periodArgKey = 'periodFilterType';

  /// The dashboard's own default, 7 days.
  static const int defaultPeriod = 1;

  static const Duration _timeout = Duration(seconds: 8);

  /// Whether [kpiArgs] already settles it, without a request.
  static bool isKnown(Map<String, dynamic>? kpiArgs) =>
      LastReading.fromArgs(kpiArgs) != null;

  /// Home's `energyCard` can be limited to today's meals, so "--" there
  /// doesn't mean "never logged": look for a meal in the widest range. When
  /// that fails, the dashboard is opened and reports the error itself.
  static Future<NutritionEntry> resolve(Map<String, dynamic>? kpiArgs) async {
    if (isKnown(kpiArgs)) {
      return NutritionEntry(NavigatorName.detail_food, kpiArgs);
    }
    try {
      final result = await FoodClient()
          .fetchInput('', '${LastReading.widestPeriod}', 1, size: 1)
          .timeout(_timeout);
      final days = result.inputs.where((day) => day.mealItems.isNotEmpty);
      if (days.isEmpty) {
        return const NutritionEntry(NavigatorName.nutrient_intro_1st_page);
      }
      final latest =
          days.map((day) => day.date ?? 0).reduce((a, b) => a > b ? a : b);
      final period = LastReading(value: '', unit: '', measuredAt: latest)
          .periodFrom(defaultPeriod);
      return NutritionEntry(NavigatorName.detail_food, {periodArgKey: period});
    } catch (_) {
      return const NutritionEntry(NavigatorName.detail_food);
    }
  }
}
