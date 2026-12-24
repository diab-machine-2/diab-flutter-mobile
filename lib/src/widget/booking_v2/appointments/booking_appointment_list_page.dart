import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/booking/booking_appointment.dart';
import 'package:medical/src/model/response/medication_order_response.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/utils/navigator_name.dart';

import '../common/booking_button.dart';
import '../common/booking_card.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_state_views.dart';
import 'booking_appointment_card.dart';
import 'booking_appointment_detail_page.dart';
import 'booking_appointment_list_cubit.dart';
import 'booking_new_booking.dart';
import 'booking_order_card.dart';
import 'booking_order_list_cubit.dart';

/// "Lịch hẹn" (DS1 Sắp tới, DS2 Đã qua, DS3 empty).
class BookingAppointmentListPage extends StatefulWidget {
  const BookingAppointmentListPage(
      {super.key, this.repository, this.orderRepository});

  /// Defaults to the shared [BookingRepository.instance].
  final BookingRepository? repository;

  /// Set when opened from "Quyền lợi": the tabs also list the medicine and lab
  /// test orders.
  final AppRepository? orderRepository;

  @override
  State<BookingAppointmentListPage> createState() =>
      _BookingAppointmentListPageState();
}

class _BookingAppointmentListPageState
    extends State<BookingAppointmentListPage> {
  late final _repository = widget.repository ?? BookingRepository.instance;
  late final _cubits = {
    for (final tab in BookingAppointmentTab.values)
      tab: BookingAppointmentListCubit(_repository, tab),
  };
  late final _orders = widget.orderRepository == null
      ? null
      : BookingOrderListCubit(widget.orderRepository!);
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<BookingAppointment> _changes;
  var _tab = BookingAppointmentTab.upcoming;
  var _openingNew = false;

  /// "Đã qua" is only asked for once it is opened.
  final _opened = {BookingAppointmentTab.upcoming};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () {
      _cubits[_tab]!.load();
      _orders?.load();
    });
    _changes = _repository.appointmentChanges.listen((_) => _warmLastMode());
    _orders?.load();
    _start();
  }

  /// Ahead of a tap on "Đặt lịch mới", so it opens the flow at once.
  void _warmLastMode() {
    if (_repository.peekLastBookedMode() == null) _repository.lastBookedMode();
  }

  /// The disk copy first (opened from a notification on a cold start).
  Future<void> _start() async {
    await _repository.warmUp();
    if (!mounted) return;
    _cubits[BookingAppointmentTab.upcoming]!.load();
    _warmLastMode();
  }

  Future<void> _new() async {
    if (_openingNew) return;
    var mode = _repository.peekLastBookedMode();
    if (mode == null) {
      setState(() => _openingNew = true);
      mode = await _repository.lastBookedMode();
      if (!mounted) return;
      setState(() => _openingNew = false);
    }
    openNewBooking(context, mode: mode, repository: _repository);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _changes.cancel();
    _orders?.close();
    for (final cubit in _cubits.values) {
      cubit.close();
    }
    super.dispose();
  }

  void _select(BookingAppointmentTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (_opened.add(tab)) _cubits[tab]!.load();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubits[_tab]!;
    return BlocBuilder<BookingAppointmentListCubit, BookingAppointmentListState>(
      bloc: cubit,
      builder: (context, state) => BookingScaffold(
        title: R.string.benefit_calendar.tr(),
        onBack: () => Navigator.of(context).pop(),
        bottom: state is BookingAppointmentListLoaded
            ? BookingButton(
                label: state.items.isEmpty
                    ? R.string.booking_book_visit.tr()
                    : R.string.booking_new.tr(),
                loading: _openingNew,
                onPressed: _new,
              )
            : null,
        body: Column(
          children: [
            _Tabs(selected: _tab, onSelect: _select),
            Expanded(
              child: IndexedStack(
                index: _tab.index,
                children: [
                  for (final tab in BookingAppointmentTab.values)
                    // Not built before: its skeleton would pulse unseen.
                    _opened.contains(tab)
                        ? _TabList(
                            cubit: _cubits[tab]!,
                            repository: _repository,
                            orders: _orders,
                          )
                        : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onSelect});

  final BookingAppointmentTab selected;
  final ValueChanged<BookingAppointmentTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: R.color.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          for (final tab in BookingAppointmentTab.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: tab == selected,
                child: Material(
                  color: tab == selected
                      ? R.color.accentColor
                      : R.color.transparent,
                  borderRadius: radius,
                  child: InkWell(
                    borderRadius: radius,
                    onTap: () => onSelect(tab),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Center(
                        child: Text(
                          switch (tab) {
                            BookingAppointmentTab.upcoming =>
                              R.string.booking_tab_upcoming.tr(),
                            BookingAppointmentTab.past =>
                              R.string.booking_tab_past.tr(),
                          },
                          style: tab == selected
                              ? R.style.boldNormalStyle
                                  .copyWith(color: R.color.white)
                              : R.style.normalTextStyle
                                  .copyWith(color: R.color.color0xff5E6566),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabList extends StatelessWidget {
  const _TabList({required this.cubit, required this.repository, this.orders});

  final BookingAppointmentListCubit cubit;
  final BookingRepository repository;
  final BookingOrderListCubit? orders;

  static const _padding = EdgeInsets.fromLTRB(12, 12, 12, 24);

  void _open(BuildContext context, BookingAppointment a) =>
      Navigator.of(context, rootNavigator: true)
          .push(bookingAppointmentRoute(a.id, repository: repository));

  void _openOrder(BuildContext context, MedicationOrderItem order) =>
      Navigator.of(context, rootNavigator: true).pushNamed(
          NavigatorName.benefit_medication_order_detail,
          arguments: {'order': order});

  Future<void> _refresh() =>
      Future.wait([cubit.load(), if (orders != null) orders!.load()]);

  void _retry() {
    cubit.retry();
    orders?.load();
  }

  @override
  Widget build(BuildContext context) {
    final orders = this.orders;
    if (orders == null) return _appointments(null);
    return BlocBuilder<BookingOrderListCubit, BookingOrderListState>(
      bloc: orders,
      builder: (_, state) => _appointments(state),
    );
  }

  Widget _appointments(BookingOrderListState? orders) {
    final hasOrders = _ordersOf(orders).isNotEmpty;
    return BlocBuilder<BookingAppointmentListCubit, BookingAppointmentListState>(
      bloc: cubit,
      builder: (context, state) => switch (state) {
        BookingAppointmentListLoading() => const _ListSkeleton(),
        // Not "no appointments yet" while an order may still come.
        BookingAppointmentListLoaded(:final items)
            when items.isEmpty && orders is BookingOrderListLoading =>
          const _ListSkeleton(),
        BookingAppointmentListError(:final failure) when !hasOrders =>
          BookingErrorView(failure: failure, onRetry: _retry),
        // The appointments failed, the orders did not.
        BookingAppointmentListError(:final failure) => _scroll(
            _loaded(
                context,
                BookingAppointmentListLoaded(const [],
                    refreshFailure: failure),
                orders),
          ),
        BookingAppointmentListLoaded() =>
          _scroll(_loaded(context, state, orders)),
      },
    );
  }

  /// The orders of this tab.
  List<MedicationOrderItem> _ordersOf(BookingOrderListState? orders) =>
      orders is BookingOrderListLoaded
          ? orders.itemsFor(cubit.tab, repository.clock.now())
          : const [];

  Widget _scroll(Widget list) => RefreshIndicator(
        color: R.color.accentColor,
        onRefresh: _refresh,
        child: list,
      );

  Widget _loaded(BuildContext context, BookingAppointmentListLoaded state,
      BookingOrderListState? orders) {
    final failure = state.refreshFailure;
    final banner = failure == null
        ? null
        : BookingErrorBanner(message: failure.displayMessage);
    final orderItems = _ordersOf(orders);
    final ordersFailed = orders is BookingOrderListError;
    if (state.items.isEmpty && orderItems.isEmpty && !ordersFailed) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (banner != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              sliver: SliverToBoxAdapter(child: banner),
            ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: BookingEmptyView(
              icon: Icons.calendar_month_outlined,
              title: R.string.booking_appointments_empty.tr(),
              message: R.string.booking_appointments_empty_message.tr(),
            ),
          ),
        ],
      );
    }
    final rows = <Widget>[
      if (banner != null) banner,
      for (final a in state.items)
        BookingAppointmentCard(
          key: ValueKey(a.id),
          appointment: a,
          clock: repository.clock,
          onTap: () => _open(context, a),
          onHoldExpired: cubit.load,
        ),
      if (state.nextCursor != null)
        _NextPage(
            key: ValueKey(state.nextCursor),
            failed: state.moreFailed,
            load: cubit.loadMore)
      // After the last page, so they don't move down as pages load.
      else
        for (final order in orderItems)
          BookingOrderCard(
              order: order, onTap: () => _openOrder(context, order)),
      if (ordersFailed) _OrdersFailed(onRetry: this.orders!.load),
    ];
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: _padding,
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => rows[i],
    );
  }
}

class _OrdersFailed extends StatelessWidget {
  const _OrdersFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => BookingCard(
        child: Column(
          children: [
            Text(
              R.string.booking_orders_load_error.tr(),
              textAlign: TextAlign.center,
              style: R.style.normalTextStyle
                  .copyWith(color: R.color.color0xff5E6566),
            ),
            TextButton(
              onPressed: onRetry,
              child: Text(
                R.string.retry.tr(),
                style: R.style.boldNormalStyle
                    .copyWith(color: R.color.accentColor),
              ),
            ),
          ],
        ),
      );
}

/// Last line of a list with more pages: loads the next one when it shows.
class _NextPage extends StatefulWidget {
  const _NextPage({super.key, required this.failed, required this.load});

  final bool failed;
  final VoidCallback load;

  @override
  State<_NextPage> createState() => _NextPageState();
}

class _NextPageState extends State<_NextPage> {
  @override
  void initState() {
    super.initState();
    if (widget.failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.load();
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 48,
        child: Center(
          child: widget.failed
              ? TextButton(
                  onPressed: widget.load,
                  child: Text(
                    R.string.retry.tr(),
                    style: R.style.boldNormalStyle
                        .copyWith(color: R.color.accentColor),
                  ),
                )
              : SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: R.color.accentColor),
                ),
        ),
      );
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) => BookingSkeletonGroup(
        child: ListView(
          padding: _TabList._padding,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: BookingCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          BookingSkeleton(width: 130, height: 20),
                          Spacer(),
                          BookingSkeleton(width: 84, height: 22, radius: 11),
                        ],
                      ),
                      SizedBox(height: 10),
                      BookingSkeleton(width: 150),
                      SizedBox(height: 14),
                      BookingSkeleton(width: 210),
                      SizedBox(height: 8),
                      BookingSkeleton(width: 170),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}
