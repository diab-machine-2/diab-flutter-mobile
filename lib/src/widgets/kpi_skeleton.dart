import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/widgets/shimmer_box.dart';

/// Shimmer placeholders for the KPI dashboards and their reading lists. Give
/// the section ones the height of what they stand for, so content replaces
/// them without a layout jump.

/// Trend chart: date pill, current value, then columns on a time axis.
class KpiChartSkeleton extends StatelessWidget {
  const KpiChartSkeleton({super.key, required this.height});

  final double height;

  static const _columns = [0.45, 0.7, 0.55, 0.9, 0.6, 0.8, 0.5];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ShimmerBuilder(
        builder: (animation) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ShimmerBox(
                  animation: animation,
                  width: 120,
                  height: 28,
                  borderRadius: BorderRadius.circular(14)),
              const SizedBox(height: 12),
              ShimmerBox(animation: animation, width: 90, height: 24),
              const SizedBox(height: 20),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final column in _columns)
                        ShimmerBox(
                            animation: animation,
                            width: 20,
                            height: constraints.maxHeight * column),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ShimmerBox(animation: animation, height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

/// Distribution card: a title, then label + bar rows.
class KpiRowsSkeleton extends StatelessWidget {
  const KpiRowsSkeleton({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: ShimmerBuilder(
        builder: (animation) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ShimmerBox(animation: animation, width: 160, height: 20),
            for (var i = 0; i < 4; i++)
              Row(
                children: [
                  ShimmerBox(animation: animation, width: 70, height: 14),
                  const SizedBox(width: 16),
                  Expanded(child: ShimmerBox(animation: animation, height: 14)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// "Kiến thức" section: a title and a row of lesson cards.
class KpiLessonSkeleton extends StatelessWidget {
  const KpiLessonSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: _cardDecoration(),
      child: ShimmerBuilder(
        builder: (animation) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ShimmerBox(animation: animation, width: 200, height: 20),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: 2,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, __) => SizedBox(
                  width: 260,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(
                          animation: animation,
                          height: 150,
                          borderRadius: BorderRadius.circular(12)),
                      const SizedBox(height: 12),
                      ShimmerBox(animation: animation, height: 16),
                      const SizedBox(height: 8),
                      ShimmerBox(animation: animation, width: 140, height: 14),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A whole dashboard, for screens that only know what to show once loaded.
class KpiDashboardSkeleton extends StatelessWidget {
  const KpiDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        children: [
          ShimmerBuilder(
            builder: (animation) => ShimmerBox(
                animation: animation,
                height: 40,
                borderRadius: BorderRadius.circular(20)),
          ),
          const SizedBox(height: 8),
          const KpiChartSkeleton(height: 320),
          const SizedBox(height: 12),
          const KpiRowsSkeleton(height: 200),
        ],
      ),
    );
  }
}

/// Reading list opened from a dashboard: a date heading and reading cards.
class KpiListSkeleton extends StatelessWidget {
  const KpiListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerBuilder(
      builder: (animation) => ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (_, index) => index == 0
            ? Align(
                alignment: Alignment.centerLeft,
                child: ShimmerBox(animation: animation, width: 110, height: 20),
              )
            : _card(animation),
      ),
    );
  }

  Widget _card(Animation<double> animation) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _line(animation, left: 110, right: 70, height: 18),
          const SizedBox(height: 14),
          _line(animation, left: 80, right: 40, height: 14),
        ],
      ),
    );
  }

  Widget _line(Animation<double> animation,
      {required double left, required double right, required double height}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ShimmerBox(animation: animation, width: left, height: height),
        ShimmerBox(animation: animation, width: right, height: height),
      ],
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
      color: R.color.white,
      borderRadius: BorderRadius.circular(16),
    );
