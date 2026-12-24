import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';

import '../booking_v2_flow_page.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_state_views.dart';
import '../flow/booking_flow_cubit.dart';
import 'booking_need_cubit.dart';

const _columns = 3;
const _pagePadding = EdgeInsets.fromLTRB(12, 16, 12, 24);
const _rowGap = 16.0;

/// Share of a grid cell's width taken by the circle (84 of 117 in Figma).
const _circleFactor = 0.72;

/// HF1 "Nhu cầu khám": pick a need; tapping one moves on (no button).
/// The next step comes from the server's flow (`stepAfter`).
class BookingNeedPage extends StatelessWidget {
  const BookingNeedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final flow = context.read<BookingFlowCubit>();
    return BlocProvider(
      create: (_) => BookingNeedCubit(flow.repository, flow.state.mode)..load(),
      child: const _BookingNeedView(),
    );
  }
}

class _BookingNeedView extends StatefulWidget {
  const _BookingNeedView();

  @override
  State<_BookingNeedView> createState() => _BookingNeedViewState();
}

class _BookingNeedViewState extends State<_BookingNeedView> {
  /// The need picked while its flow (or the entry point's check) is on its
  /// way: it shows a spinner and further taps are ignored.
  String? _pickingId;

  Future<void> _pick(BuildContext context, BookingSpecialty specialty) async {
    // A push already started (double tap): this route is no longer on top.
    if (_pickingId != null || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    setState(() => _pickingId = specialty.id);
    try {
      final flow = context.read<BookingFlowCubit>();
      flow.selectSpecialty(specialty);
      // The next screen depends on this need's flow; it is usually cached.
      await flow.flowSettled();
      if (!await flow.entryAllowed) return;
      // Back was pressed while waiting.
      if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      final next = flow.state.stepAfter(BookingStep.need);
      if (next != null) pushBookingStep(context, next);
    } finally {
      if (mounted) setState(() => _pickingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BookingScaffold(
      title: R.string.booking_need_title.tr(),
      onBack: () => popBookingStep(context),
      backgroundColor: R.color.white,
      body: BlocBuilder<BookingNeedCubit, BookingNeedState>(
        builder: (context, state) => switch (state) {
          BookingNeedInitial() || BookingNeedLoading() => const _NeedSkeleton(),
          BookingNeedLoaded(:final grid) => ListView(
              padding: _pagePadding,
              children: [
                _NeedGrid(
                  items: grid,
                  itemBuilder: (s) => _NeedItem(
                    specialty: s,
                    loading: s.id == _pickingId,
                    onTap: () => _pick(context, s),
                  ),
                ),
              ],
            ),
          BookingNeedEmpty() => BookingEmptyView(
              icon: Icons.medical_services_outlined,
              title: R.string.booking_need_empty.tr(),
              message: R.string.booking_try_later.tr(),
            ),
          BookingNeedError(:final failure) => BookingErrorView(
              failure: failure,
              onRetry: context.read<BookingNeedCubit>().retry,
            ),
        },
      ),
    );
  }
}

/// Rows of [_columns] equal cells; heights follow the labels, so large
/// text never overflows (a SliverGrid would need a fixed cell height).
class _NeedGrid<T> extends StatelessWidget {
  const _NeedGrid({required this.items, required this.itemBuilder});

  final List<T> items;
  final Widget Function(T item) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += _columns) {
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : _rowGap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + _columns; j++)
              Expanded(
                child: j < items.length
                    ? itemBuilder(items[j])
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

class _NeedItem extends StatelessWidget {
  const _NeedItem({
    required this.specialty,
    required this.loading,
    required this.onTap,
  });

  final BookingSpecialty specialty;

  /// Picked, the next screen is on its way.
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = specialty.name ?? '';
    return Semantics(
      button: true,
      label: name,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: R.color.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FractionallySizedBox(
                  widthFactor: _circleFactor,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _NeedCircle(iconUrl: specialty.iconUrl),
                        if (loading)
                          CircularProgressIndicator(
                            strokeWidth: 3,
                            color: R.color.mainColor,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: R.style.boldNormalStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NeedCircle extends StatelessWidget {
  const _NeedCircle({required this.iconUrl});

  final String? iconUrl;

  @override
  Widget build(BuildContext context) {
    final url = iconUrl;
    const placeholder = _NeedPlaceholderIcon();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: R.color.homeMetricCircleBg,
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: url == null || url.isEmpty
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class _NeedPlaceholderIcon extends StatelessWidget {
  const _NeedPlaceholderIcon();

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
        widthFactor: 0.5,
        heightFactor: 0.5,
        child: FittedBox(
          child:
              Icon(Icons.medical_services_outlined, color: R.color.mainColor),
        ),
      );
}

/// Loading grid (no cache yet): circles and label bars.
class _NeedSkeleton extends StatelessWidget {
  const _NeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return BookingSkeletonGroup(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: _pagePadding,
        children: [
          _NeedGrid<int>(
            items: List.generate(9, (i) => i),
            itemBuilder: (_) => const Padding(
              padding: EdgeInsets.all(4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FractionallySizedBox(
                    widthFactor: _circleFactor,
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: BookingSkeleton(radius: 999),
                    ),
                  ),
                  SizedBox(height: 10),
                  FractionallySizedBox(
                    widthFactor: 0.7,
                    child: BookingSkeleton(height: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
