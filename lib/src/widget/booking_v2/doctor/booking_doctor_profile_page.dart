import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';

import '../common/booking_button.dart';
import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_skeleton.dart';
import '../common/booking_stars.dart';
import '../common/booking_state_views.dart';
import 'booking_doctor_avatar.dart';
import 'booking_doctor_profile_cubit.dart';

/// Opens BS2b over HF2c. True when the user tapped "Chọn bác sĩ này".
Future<bool> openBookingDoctorProfile(
  BuildContext context, {
  required BookingRepository repository,
  required BookingDoctor doctor,
  required BookingMode mode,
}) async {
  final chosen = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'doctor_profile'),
      builder: (_) => BlocProvider(
        create: (_) => BookingDoctorProfileCubit(repository, doctor)..load(),
        child: BookingDoctorProfilePage(doctor: doctor, mode: mode),
      ),
    ),
  );
  return chosen ?? false;
}

/// BS2b "Hồ sơ bác sĩ".
///
/// The header and the price come from [doctor] as listed on HF2c, so they
/// never differ from the card just tapped; the cubit brings the rest.
class BookingDoctorProfilePage extends StatelessWidget {
  const BookingDoctorProfilePage({
    super.key,
    required this.doctor,
    required this.mode,
  });

  final BookingDoctor doctor;
  final BookingMode mode;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingDoctorProfileCubit>().state;
    return BookingScaffold(
      title: R.string.doctor_name.tr(),
      onBack: () => Navigator.of(context).maybePop(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(doctor: doctor),
          Expanded(
            child: switch (state) {
              BookingDoctorProfileLoading() => const _DetailsSkeleton(),
              BookingDoctorProfileError(:final failure) => BookingErrorView(
                  failure: failure,
                  onRetry: context.read<BookingDoctorProfileCubit>().retry,
                ),
              BookingDoctorProfileLoaded(:final doctor) =>
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Details(doctor: doctor),
                      _Reviews(reviews: doctor.reviews),
                    ],
                  ),
                ),
            },
          ),
        ],
      ),
      bottom: _ChooseBar(doctor: doctor, mode: mode),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.doctor});

  final BookingDoctor doctor;

  @override
  Widget build(BuildContext context) {
    final specialties = bookingDoctorSpecialtyLine(doctor);
    final years = doctor.yearsExperience;
    return ColoredBox(
      color: R.color.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            BookingDoctorAvatar(doctor: doctor, size: 80),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(doctor.nameForDisplay, style: R.style.boldLargeStyle),
                  if (specialties.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      specialties,
                      style: R.style.smallTextStyle
                          .copyWith(color: R.color.main_1),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (years != null && years > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      R.string.booking_doctor_experience.tr(args: ['$years']),
                      style: R.style.smallTextStyle
                          .copyWith(color: R.color.color0xff5E6566),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One white card; a part without data is left out.
class _Details extends StatelessWidget {
  const _Details({required this.doctor});

  final BookingDoctor doctor;

  static List<String> _clean(Iterable<String?> values) => [
        for (final v in values)
          if ((v ?? '').trim().isNotEmpty) v!.trim(),
      ];

  @override
  Widget build(BuildContext context) {
    final bio = (doctor.bio ?? '').trim();
    final specialties = bookingDoctorSpecialtyLine(doctor);
    final education = _clean([
      for (final e in doctor.education)
        _clean([e.major, e.school]).join(' · '),
    ]);
    final languages = _clean(doctor.languages).join(' · ');
    final parts = <Widget>[
      if (bio.isNotEmpty) _Bio(text: bio),
      if (specialties.isNotEmpty)
        _Section(
          title: R.string.booking_doctor_expertise.tr(),
          lines: [specialties],
        ),
      if (education.isNotEmpty)
        _Section(title: R.string.dao_tao.tr(), lines: education),
      if (languages.isNotEmpty)
        _Section(title: R.string.language.tr(), lines: [languages]),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return BookingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0)
              Divider(height: 25, color: R.color.color0xffDADEDF),
            part,
          ],
        ],
      ),
    );
  }
}

/// "Đánh giá": left out until the server returns reviews.
class _Reviews extends StatelessWidget {
  const _Reviews({required this.reviews});

  final List<BookingReview> reviews;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final r in reviews)
        if ((r.score ?? 0) > 0 ||
            (r.label ?? '').trim().isNotEmpty ||
            (r.comment ?? '').trim().isNotEmpty)
          r,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
          child: Text(
            R.string.customer_rating.tr(),
            style: R.style.boldNormalStyle,
          ),
        ),
        BookingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, review) in shown.indexed) ...[
                if (i > 0) Divider(height: 25, color: R.color.color0xffDADEDF),
                _Review(review: review),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.review});

  final BookingReview review;

  @override
  Widget build(BuildContext context) {
    final score = review.score ?? 0;
    final label = (review.label ?? '').trim();
    final comment = (review.comment ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (label.isNotEmpty) Text(label, style: R.style.boldNormalStyle),
            if (score > 0)
              Semantics(
                label: '${score.round()}/5',
                child: BookingStars(score: score),
              ),
          ],
        ),
        if (comment.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(comment, style: R.style.normalTextStyle),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style:
              R.style.smallTextStyle.copyWith(color: R.color.color0xff5E6566),
        ),
        for (final line in lines) ...[
          const SizedBox(height: 4),
          Text(line, style: R.style.normalTextStyle),
        ],
      ],
    );
  }
}

/// The bio, cut to [_maxLines] with "Xem thêm" when it is longer.
class _Bio extends StatefulWidget {
  const _Bio({required this.text});

  final String text;

  @override
  State<_Bio> createState() => _BioState();
}

class _BioState extends State<_Bio> {
  static const _maxLines = 3;

  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(
          R.style.normalTextStyle,
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _maxLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _open ? null : _maxLines,
              overflow: _open ? null : TextOverflow.ellipsis,
            ),
            if (long)
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 40),
                  alignment: Alignment.centerLeft,
                  foregroundColor: R.color.main_1,
                ),
                child: Text(
                  _open ? R.string.show_less.tr() : R.string.show_more.tr(),
                  style: R.style.boldSmallStyle
                      .copyWith(color: R.color.main_1),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ChooseBar extends StatelessWidget {
  const _ChooseBar({required this.doctor, required this.mode});

  final BookingDoctor doctor;
  final BookingMode mode;

  @override
  Widget build(BuildContext context) {
    final price = doctor.priceFor(mode);
    final minutes = doctor.durationMinutes;
    final free = (doctor.nextAvailableAt ?? '').isNotEmpty ||
        doctor.nextSessions.isNotEmpty;
    final grey =
        R.style.smallTextStyle.copyWith(color: R.color.color0xff5E6566);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!free) ...[
          Text(
            R.string.booking_no_free_time.tr(),
            style: grey,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            if (price != null || minutes != null) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (price != null)
                    Text(
                      bookingPrice(price),
                      style: R.style.boldLargeStyle
                          .copyWith(color: R.color.main_1),
                    ),
                  if (minutes != null)
                    Text(
                      R.string.booking_doctor_minutes.tr(args: ['$minutes']),
                      style: grey,
                    ),
                ],
              ),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: BookingButton(
                label: R.string.booking_doctor_choose_this.tr(),
                onPressed: free ? () => Navigator.of(context).pop(true) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DetailsSkeleton extends StatelessWidget {
  const _DetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const BookingSkeletonGroup(
      child: SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(12, 16, 12, 24),
        child: BookingCard(
          child: Column(
            children: [
              BookingSkeleton(height: 40),
              SizedBox(height: 16),
              BookingSkeleton(height: 40),
              SizedBox(height: 16),
              BookingSkeleton(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
