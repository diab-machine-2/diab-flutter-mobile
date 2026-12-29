import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';

import '../booking_v2_flow_page.dart';
import '../common/booking_button.dart';
import '../common/booking_card.dart';
import '../common/booking_icons.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_stars.dart';
import '../common/booking_state_views.dart';
import '../flow/booking_flow_cubit.dart';
import 'booking_branch_map.dart';
import 'booking_branch_sort.dart';
import 'booking_clinic_cubit.dart';

/// HF2 "Phòng khám" (offline) / HF2-1 "Phòng khám trực tuyến" (online).
///
/// Offline, a clinic with branches opens its branch list in place (HF2b,
/// 2i) and the branch is the pick; a clinic without branches is picked
/// straight away (2j). Online, the clinic is the pick. The bottom button
/// stays locked until the pick is complete (2c).
class BookingClinicPage extends StatelessWidget {
  const BookingClinicPage({super.key, this.locate});

  /// Tests replace the OS location prompt.
  final BookingLocator? locate;

  @override
  Widget build(BuildContext context) {
    final flow = context.read<BookingFlowCubit>();
    final s = flow.state;
    return BlocProvider(
      create: (_) => BookingClinicCubit(
        flow.repository,
        mode: s.mode,
        specialtyId: s.specialty?.id,
        askLocation:
            s.flow?.askLocation ?? s.steps.contains(BookingStep.location),
        locate: locate,
      )..load(),
      child: const _BookingClinicView(),
    );
  }
}

/// Route argument of HF2 opened before the server's flow is known.
class BookingFlowPendingHint {
  const BookingFlowPendingHint();
}

/// HF2 opened before the server's flow is known (3d "Khám tại phòng khám"):
/// its skeleton, then HF2 itself, or the step that flow goes to instead.
class BookingClinicPendingPage extends StatefulWidget {
  const BookingClinicPendingPage({super.key});

  @override
  State<BookingClinicPendingPage> createState() =>
      _BookingClinicPendingPageState();
}

class _BookingClinicPendingPageState extends State<BookingClinicPendingPage> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final flow = context.read<BookingFlowCubit>();
    await flow.flowSettled();
    // Left while waiting: the screen on top is not this one.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final next = flow.state.stepAfter(BookingStep.need);
    if (next == null ||
        next == BookingStep.clinic ||
        next == BookingStep.branch) {
      setState(() => _ready = true);
    } else {
      Navigator.of(context).pushReplacementNamed(next.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const BookingClinicPage();
    return BookingScaffold(
      title: R.string.booking_clinic_title.tr(),
      onBack: () => popBookingStep(context),
      body: const _ClinicListSkeleton(),
    );
  }
}

class _BookingClinicView extends StatefulWidget {
  const _BookingClinicView();

  @override
  State<_BookingClinicView> createState() => _BookingClinicViewState();
}

class _BookingClinicViewState extends State<_BookingClinicView> {
  /// The clinic whose branch list is open; one at a time.
  String? _expandedId;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Back from a later step, or a clinic fixed by the entry point: show
    // its branches again.
    final flow = context.read<BookingFlowCubit>().state;
    if (_picksBranch(flow, flow.clinic)) _expandedId = flow.clinic?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkExpanded(context.read<BookingClinicCubit>().state);
    });
  }

  /// The open list's branches are the ones worth asking the times of.
  void _checkExpanded(BookingClinicState state) {
    if (_expandedId == null || state is! BookingClinicLoaded) return;
    for (final clinic in state.clinics) {
      if (clinic.id == _expandedId) {
        context.read<BookingClinicCubit>().checkBranches(clinic);
      }
    }
  }

  /// Whether picking [clinic] means picking one of its branches.
  static bool _picksBranch(BookingFlowState flow, BookingClinic? clinic) =>
      clinic != null &&
      flow.mode == BookingMode.offline &&
      clinic.branches.isNotEmpty &&
      flow.flow?.chooseBranch != false;

  void _tapClinic(BookingFlowState flow, BookingClinic clinic) {
    if (_picksBranch(flow, clinic)) {
      setState(() => _expandedId = _expandedId == clinic.id ? null : clinic.id);
      _checkExpanded(context.read<BookingClinicCubit>().state);
      return;
    }
    setState(() => _expandedId = null);
    if (flow.clinic?.id != clinic.id) {
      context.read<BookingFlowCubit>().selectClinic(clinic);
    }
  }

  void _tapBranch(
      BookingFlowState flow, BookingClinic clinic, BookingBranchItem item) {
    if (!item.isSelectable) return;
    final cubit = context.read<BookingFlowCubit>();
    if (flow.clinic?.id != clinic.id) cubit.selectClinic(clinic);
    if (cubit.state.branch?.id != item.branch.id) {
      cubit.selectBranch(item.branch);
    }
  }

  Future<void> _next(BookingFlowState flow) async {
    final next = flow.stepAfter(BookingStep.clinic);
    if (next == null || _leaving) return;
    _leaving = true;
    pushBookingStep(context, next);
    // Re-armed once the push has started, so a double tap can't push twice.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _leaving = false;
  }

  @override
  Widget build(BuildContext context) {
    final flow = context.watch<BookingFlowCubit>().state;
    final online = flow.mode == BookingMode.online;
    final state = context.watch<BookingClinicCubit>().state;
    final clinics = state is BookingClinicLoaded ? state.clinics : null;
    final picked = clinics == null
        ? null
        : clinics.where((c) => c.id == flow.clinic?.id).firstOrNull;
    final expanded = clinics?.where((c) => c.id == _expandedId).firstOrNull;
    final choosesBranch = _picksBranch(flow, expanded ?? picked);
    final ready = picked != null &&
        state is BookingClinicLoaded &&
        // The flow of a newly picked clinic decides whether it has a branch
        // pick: wait for it.
        !flow.flowPending &&
        (!_picksBranch(flow, picked) ||
            // Still bookable after a refresh, and the open list is the one
            // the pick belongs to.
            ((_expandedId == null || _expandedId == picked.id) &&
                state.branchesOf(picked).any(
                    (i) => i.branch.id == flow.branch?.id && i.isSelectable)));

    final page = BookingScaffold(
      title: online
          ? R.string.booking_clinic_online_title.tr()
          : R.string.booking_clinic_title.tr(),
      onBack: () => popBookingStep(context),
      bottom: state is BookingClinicLoaded
          ? BookingButton(
              label: choosesBranch
                  ? R.string.booking_branch_choose.tr()
                  : R.string.booking_clinic_choose.tr(),
              onPressed: ready ? () => _next(flow) : null,
            )
          : null,
      body: switch (state) {
        BookingClinicLoading() => const _ClinicListSkeleton(),
        BookingClinicError(:final failure) => BookingErrorView(
            failure: failure,
            onRetry: context.read<BookingClinicCubit>().retry,
          ),
        BookingClinicEmpty() => BookingEmptyView(
            icon: Icons.local_hospital_outlined,
            title: R.string.booking_clinic_empty.tr(),
            message: R.string.booking_clinic_empty_message.tr(),
          ),
        BookingClinicLoaded() => ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: state.clinics.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final clinic = state.clinics[i];
              final branches = _picksBranch(flow, clinic);
              return _ClinicCard(
                clinic: clinic,
                online: online,
                showBranchCount: branches,
                expanded: branches && _expandedId == clinic.id,
                selected: picked?.id == clinic.id &&
                    (!branches || flow.branch != null),
                pickedBranch: branches && picked?.id == clinic.id
                    ? flow.branch?.name
                    : null,
                onTap: () => _tapClinic(flow, clinic),
                branchList: branches && _expandedId == clinic.id
                    ? _BranchList(
                        items: state.branchesOf(clinic),
                        nearby: state.showsDistance(clinic),
                        selectedId: flow.clinic?.id == clinic.id
                            ? flow.branch?.id
                            : null,
                        onTap: (item) => _tapBranch(flow, clinic, item),
                        onCollapse: () => setState(() => _expandedId = null),
                        onRetry: state.scheduleFailed(clinic)
                            ? () => context
                                .read<BookingClinicCubit>()
                                .checkBranches(clinic, retry: true)
                            : null,
                      )
                    : null,
              );
            },
          ),
      },
    );
    return BlocListener<BookingClinicCubit, BookingClinicState>(
      listener: (_, state) => _checkExpanded(state),
      child: page,
    );
  }
}

class _ClinicCard extends StatelessWidget {
  const _ClinicCard({
    required this.clinic,
    required this.online,
    required this.showBranchCount,
    required this.expanded,
    required this.selected,
    required this.onTap,
    this.pickedBranch,
    this.branchList,
  });

  /// Name of the branch picked in this clinic, shown while its list is shut.
  final String? pickedBranch;
  final BookingClinic clinic;
  final bool online;
  final bool showBranchCount;
  final bool expanded;
  final bool selected;
  final VoidCallback onTap;
  final Widget? branchList;

  @override
  Widget build(BuildContext context) {
    final specialties = bookingClinicSpecialtyLine(clinic);
    final rating = clinic.ratingAverage;
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _ClinicLogo(clinic: clinic, online: online),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                clinic.name ?? '',
                style: R.style.boldLargeStyle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              // No stars until the clinic has a rating.
              if (rating != null && rating > 0) ...[
                const SizedBox(height: 2),
                _Rating(average: rating, count: clinic.ratingCount),
              ],
              if (specialties.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  specialties,
                  style: R.style.smallTextStyle
                      .copyWith(color: R.color.color0xff5E6566),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (showBranchCount && !expanded) ...[
                const SizedBox(height: 2),
                Text(
                  pickedBranch ??
                      R.string.booking_branch_count
                          .tr(args: ['${clinic.branches.length}']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: R.style.boldSmallStyle.copyWith(color: R.color.main_1),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (showBranchCount)
          Icon(
            expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            color: R.color.textDark,
          )
        else if (selected && !online)
          Icon(Icons.radio_button_checked, color: R.color.mainColor),
      ],
    );

    return BookingCard(
      selected: selected,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            selected: selected,
            expanded: showBranchCount ? expanded : null,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: header,
              ),
            ),
          ),
          if (branchList != null) branchList!,
        ],
      ),
    );
  }
}

class _ClinicLogo extends StatelessWidget {
  const _ClinicLogo({required this.clinic, required this.online});

  final BookingClinic clinic;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final url = clinic.logoUrl;
    final fallback = Container(
      alignment: Alignment.center,
      color: R.color.backgroundColorNew,
      child: Text(
        bookingClinicInitials(clinic.name),
        style: R.style.boldLargeStyle.copyWith(color: R.color.main_1),
        maxLines: 1,
        textScaler: TextScaler.noScaling,
      ),
    );
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox.square(
        dimension: 48,
        child: url == null || url.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
    return ExcludeSemantics(
      child: online ? BookingOnlineBadge(logo: logo) : logo,
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.average, required this.count});

  final double average;
  final int count;

  @override
  Widget build(BuildContext context) {
    final style =
        R.style.smallTextStyle.copyWith(color: R.color.color0xff5E6566);
    return Row(
      children: [
        BookingStars(score: average),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '${NumberFormat('0.0', context.locale.toString()).format(average)} ($count)',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// HF2b / 2g / 2d: the branches of the open clinic, in place.
class _BranchList extends StatelessWidget {
  const _BranchList({
    required this.items,
    required this.nearby,
    required this.selectedId,
    required this.onTap,
    required this.onCollapse,
    this.onRetry,
  });

  final List<BookingBranchItem> items;
  final bool nearby;
  final String? selectedId;
  final ValueChanged<BookingBranchItem> onTap;
  final VoidCallback onCollapse;

  /// Asks again for the schedules that could not be loaded.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, color: R.color.color0xffDADEDF),
          Semantics(
            button: true,
            expanded: true,
            child: InkWell(
              onTap: onCollapse,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        nearby
                            ? R.string.booking_branch_nearby.tr()
                            : R.string.booking_branch_list.tr(),
                        style: R.style.boldSmallStyle
                            .copyWith(color: R.color.mainColor),
                      ),
                    ),
                    Icon(Icons.keyboard_arrow_up, color: R.color.textDark),
                  ],
                ),
              ),
            ),
          ),
          for (final item in items) ...[
            _BranchRow(
              item: item,
              selected: item.branch.id == selectedId,
              onTap: () => onTap(item),
            ),
            const SizedBox(height: 8),
          ],
          if (onRetry != null)
            Align(
              child: TextButton.icon(
                onPressed: onRetry,
                style:
                    TextButton.styleFrom(foregroundColor: R.color.accentColor),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(
                  R.string.retry.tr(),
                  style: R.style.boldSmallStyle
                      .copyWith(color: R.color.accentColor),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BranchRow extends StatelessWidget {
  const _BranchRow({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BookingBranchItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final branch = item.branch;
    final enabled = item.isSelectable;
    final grey = R.color.color0xff5E6566;
    final distance = item.distanceKm;
    final showsMap = selected && branch.hasLocation;
    // The map block below repeats the address in full.
    final address = showsMap ? '' : (branch.address ?? '').trim();
    final reason = enabled
        ? null
        : branch.isTemporarilyClosed
            ? R.string.booking_branch_closed.tr()
            : switch (item.schedule) {
                // Not "Hết lịch" before the answer is in.
                BookingBranchSchedule.checking => null,
                BookingBranchSchedule.failed =>
                  R.string.booking_branch_unknown.tr(),
                _ => R.string.booking_branch_full.tr(),
              };
    final radius = BorderRadius.circular(12);

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            size: 22,
            color: selected ? R.color.mainColor : R.color.color0xffDADEDF,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                branch.name ?? '',
                style: R.style.semiBoldNormalStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (distance != null || address.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    if (distance != null) ...[
                      TextSpan(
                        text: R.string.booking_distance_km.tr(args: [
                          bookingDistanceNumber(
                              distance, context.locale.toString()),
                        ]),
                        style: R.style.boldSmallStyle
                            .copyWith(color: R.color.main_1),
                      ),
                      if (address.isNotEmpty) const TextSpan(text: ' · '),
                    ],
                    TextSpan(text: address),
                  ]),
                  style: R.style.smallTextStyle.copyWith(color: grey),
                  maxLines: selected ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        if (reason != null) ...[
          const SizedBox(width: 8),
          // Large text: the chip shrinks (ellipsis) before the name does.
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _ReasonChip(
                  label: reason, closed: branch.isTemporarilyClosed),
            ),
          ),
        ],
      ],
    );

    return Semantics(
      button: enabled,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Container(
          decoration: BoxDecoration(
            color: selected ? R.color.backgroundColorNew : R.color.white,
            borderRadius: radius,
            border: Border.all(
              color: selected ? R.color.mainColor : R.color.color0xffDADEDF,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    row,
                    // 2i: the map shows for the picked branch only.
                    if (showsMap) ...[
                      const SizedBox(height: 12),
                      BookingBranchMap(branch: branch),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.label, required this.closed});

  final String label;
  final bool closed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: closed
            ? R.color.bookingStatusNeutralBg
            : R.color.bookingStatusWarningBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: R.style.semiBoldSmallStyle.copyWith(
          color: closed ? R.color.color0xff5E6566 : R.color.color0xff95682E,
        ),
      ),
    );
  }
}

/// 2f: two clinic cards in grey.
class _ClinicListSkeleton extends StatelessWidget {
  const _ClinicListSkeleton();

  @override
  Widget build(BuildContext context) {
    return BookingSkeletonGroup(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        physics: const NeverScrollableScrollPhysics(),
        children: const [
          BookingCardSkeleton(rows: 3),
          SizedBox(height: 12),
          BookingCardSkeleton(rows: 1),
        ],
      ),
    );
  }
}
