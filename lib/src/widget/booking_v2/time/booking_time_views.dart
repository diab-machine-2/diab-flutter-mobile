import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_skeleton.dart';
import '../doctor/booking_doctor_avatar.dart';
import 'booking_slot_view.dart';
import 'booking_time_cubit.dart';

/// The doctor above the times of HF3 and "Đổi lịch".
class BookingDoctorSummary extends StatelessWidget {
  const BookingDoctorSummary({super.key, required this.doctor, this.specialties});

  final BookingDoctor doctor;

  /// Defaults to the doctor's own list.
  final String? specialties;

  @override
  Widget build(BuildContext context) {
    final specialties = this.specialties ?? bookingDoctorSpecialtyLine(doctor);
    return BookingCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          BookingDoctorAvatar(doctor: doctor, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doctor.nameForDisplay, style: R.style.boldNormalStyle),
                if (specialties.isNotEmpty)
                  Text(
                    specialties,
                    style: R.style.smallTextStyle
                        .copyWith(color: R.color.color0xff5E6566),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Ngày · Trong 30 ngày tới", the date strip and the selected day's times.
class BookingTimeCard extends StatelessWidget {
  const BookingTimeCard({
    super.key,
    required this.state,
    required this.selected,
    required this.locale,
    required this.onDay,
    required this.onSlot,
  });

  final BookingTimeLoaded state;
  final BookingSlot? selected;
  final String locale;
  final ValueChanged<BookingSlotDay> onDay;
  final ValueChanged<BookingSlot> onSlot;

  @override
  Widget build(BuildContext context) {
    final days = state.days;
    final day = (selected == null
            ? null
            : days
                .where((d) => d.slots.any((s) => s.startAt == selected!.startAt))
                .firstOrNull) ??
        days.first;
    final groups = day.slotsByPeriod;
    return BookingCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(),
          const SizedBox(height: 12),
          _DateStrip(days: days, selected: day, locale: locale, onTap: onDay),
          for (final entry in groups.entries)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
              child: _PeriodGroup(
                period: entry.key,
                slots: entry.value,
                selectedAt: selected?.startAt,
                onTap: onSlot,
              ),
            ),
        ],
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Text(R.string.booking_time_day.tr(), style: R.style.boldLargeStyle),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              R.string.booking_time_within_days.tr(args: ['30']),
              textAlign: TextAlign.end,
              style: R.style.smallTextStyle
                  .copyWith(color: R.color.color0xff5E6566),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateStrip extends StatefulWidget {
  const _DateStrip({
    required this.days,
    required this.selected,
    required this.locale,
    required this.onTap,
  });

  final List<BookingSlotDay> days;
  final BookingSlotDay selected;
  final String locale;
  final ValueChanged<BookingSlotDay> onTap;

  @override
  State<_DateStrip> createState() => _DateStripState();
}

class _DateStripState extends State<_DateStrip> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_DateStrip old) {
    super.didUpdateWidget(old);
    if (old.selected.date != widget.selected.date) _reveal();
  }

  /// A day picked from HF2c may be far right: bring it into view.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _selectedKey.currentContext;
      if (target == null || !mounted) return;
      Scrollable.ensureVisible(target,
          alignment: 0.5, duration: const Duration(milliseconds: 200));
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: widget.days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final day = widget.days[i];
          final date = BookingTime.wall(day.date);
          final selected = day.date == widget.selected.date;
          return _DayChip(
            key: selected ? _selectedKey : null,
            date: date,
            selected: selected,
            locale: widget.locale,
            onTap: () => widget.onTap(day),
          );
        },
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.date,
    required this.selected,
    required this.locale,
    required this.onTap,
  });

  final DateTime? date;
  final bool selected;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = date;
    if (d == null) return const SizedBox.shrink();
    final color = selected ? R.color.main_1 : R.color.textDark;
    final style = (selected ? R.style.boldNormalStyle : R.style.normalTextStyle)
        .copyWith(color: color);
    return Semantics(
      label: bookingFullDate(d, locale),
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: Material(
        color: R.color.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected ? R.color.main_1 : R.color.color0xffDADEDF,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(bookingShortWeekday(d, locale),
                      style: style.copyWith(fontSize: 13)),
                  Text(bookingDayMonth(d), style: style),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Chiều" and its times, three a row. Full or past times are greyed out
/// and cannot be picked (3c).
class _PeriodGroup extends StatelessWidget {
  const _PeriodGroup({
    required this.period,
    required this.slots,
    required this.selectedAt,
    required this.onTap,
  });

  final BookingDayPeriod period;
  final List<BookingSlot> slots;
  final String? selectedAt;
  final ValueChanged<BookingSlot> onTap;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          bookingPeriodLabel(period),
          style:
              R.style.smallTextStyle.copyWith(color: R.color.color0xff5E6566),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final width = (constraints.maxWidth - 2 * _gap) / 3;
          return Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final s in slots)
                SizedBox(
                  width: width,
                  child: _SlotChip(
                    slot: s,
                    selected: s.startAt == selectedAt,
                    onTap: () => onTap(s),
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({
    required this.slot,
    required this.selected,
    required this.onTap,
  });

  final BookingSlot slot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final at = BookingTime.wall(slot.startAt);
    final label = at == null ? '' : bookingHour(at);
    final enabled = slot.isSelectable;
    final textColor = !enabled
        ? R.color.bookingDisabledText
        : selected
            ? R.color.main_1
            : R.color.textDark;
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      selected: selected,
      excludeSemantics: true,
      child: Material(
        color: enabled ? R.color.white : R.color.bookingStatusNeutralBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? R.color.main_1
                : enabled
                    ? R.color.color0xffDADEDF
                    : R.color.bookingStatusNeutralBg,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              child: Text(
                label,
                style: (selected
                        ? R.style.boldNormalStyle
                        : R.style.normalTextStyle)
                    .copyWith(color: textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 3f: the card's shape, with grey blocks for the days and times.
class BookingTimeSkeleton extends StatelessWidget {
  const BookingTimeSkeleton({super.key, this.header = const []});

  /// What the loaded screen shows above the times.
  final List<Widget> header;

  @override
  Widget build(BuildContext context) {
    Widget grid() => LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 16) / 3;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < 6; i++)
                BookingSkeleton(width: w, height: 44, radius: 8),
            ],
          );
        });
    return BookingSkeletonGroup(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          ...header,
          BookingCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BookingSkeleton(width: 80, height: 18),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < 5; i++) ...[
                      const Expanded(
                          child: BookingSkeleton(height: 56, radius: 8)),
                      if (i < 4) const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                const BookingSkeleton(width: 48, height: 12),
                const SizedBox(height: 8),
                grid(),
                const SizedBox(height: 16),
                const BookingSkeleton(width: 48, height: 12),
                const SizedBox(height: 8),
                grid(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 3c / 3d: the date card with the reason nothing can be picked.
class BookingNoTimeCard extends StatelessWidget {
  const BookingNoTimeCard({super.key, required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return BookingCard(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(),
          const SizedBox(height: 32),
          ExcludeSemantics(
            child: Icon(Icons.calendar_month, size: 32, color: R.color.main_1),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: R.style.boldNormalStyle,
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: R.style.smallTextStyle
                      .copyWith(color: R.color.color0xff5E6566),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
