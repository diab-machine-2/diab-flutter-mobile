import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/widget/Food/nutrition_entry.dart';
import 'package:medical/src/widgets/kpi_skeleton.dart';

/// Opened from Home when the nutrition KPI shows "--": a skeleton of the
/// dashboard while [NutritionEntry] finds out which screen to show, which
/// then takes this page's place (no second transition, no extra back step).
class NutritionOpeningPage extends StatefulWidget {
  const NutritionOpeningPage({super.key, this.kpiArgs});

  final Map<String, dynamic>? kpiArgs;

  @override
  State<NutritionOpeningPage> createState() => _NutritionOpeningPageState();
}

class _NutritionOpeningPageState extends State<NutritionOpeningPage> {
  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final entry = await NutritionEntry.resolve(widget.kpiArgs);
    if (!mounted) return;
    final route = ModalRoute.of(context)!;
    // A route replaced mid-transition would stay stuck where it was.
    await _transitionEnd(route.animation!);
    // Closed by the user meanwhile.
    if (!mounted || !route.isActive) return;
    final navigator = Navigator.of(context);
    navigator.replace(
      oldRoute: route,
      newRoute: navigator.widget.onGenerateRoute!(
          RouteSettings(name: entry.route, arguments: entry.args))!,
    );
  }

  Future<void> _transitionEnd(Animation<double> animation) {
    bool ended(AnimationStatus status) =>
        status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed;
    if (ended(animation.status)) return Future.value();
    final completer = Completer<void>();
    void listener(AnimationStatus status) {
      if (!ended(status)) return;
      animation.removeStatusListener(listener);
      completer.complete();
    }

    animation.addStatusListener(listener);
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: R.color.backgroundColorNew,
      appBar: AppBar(
        backgroundColor: R.color.greenGradientBottom,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.arrow_back, color: R.color.white),
        ),
        leadingWidth: 30,
        centerTitle: false,
        title: Text(
          R.string.dinh_duong.tr(),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: R.color.white,
          ),
        ),
      ),
      body: const SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        child: KpiDashboardSkeleton(),
      ),
    );
  }
}
