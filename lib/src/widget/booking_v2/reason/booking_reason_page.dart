import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/res/R.dart';
import 'package:medical/res/text_styles_extension.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_time.dart';

import '../booking_v2_flow_page.dart';
import '../common/booking_button.dart';
import '../common/booking_card.dart';
import '../common/booking_date_format.dart';
import '../common/booking_edit_button.dart';
import '../common/booking_photo_viewer.dart';
import '../common/booking_scaffold.dart';
import '../common/booking_support_sheet.dart';
import '../doctor/booking_doctor_avatar.dart';
import '../flow/booking_flow_cubit.dart';
import 'booking_note_suggestion.dart';
import 'booking_photo_source.dart';
import 'booking_photo_strip.dart';

/// HF4 "Lý do khám & triệu chứng" (4b–4g). Everything entered goes straight
/// to [BookingFlowCubit], so going back and forth never loses it.
class BookingReasonPage extends StatefulWidget {
  const BookingReasonPage({super.key, this.photoPicker = pickBookingPhotos});

  final BookingPhotoPicker photoPicker;

  @override
  State<BookingReasonPage> createState() => _BookingReasonPageState();
}

class _BookingReasonPageState extends State<BookingReasonPage> {
  late final BookingFlowCubit _flow = context.read<BookingFlowCubit>();
  late final _note = TextEditingController(text: _flow.state.note);
  final _noteFocus = FocusNode();
  bool _leaving = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _note.addListener(() => _flow.setNote(_note.text));
  }

  @override
  void dispose() {
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    if (_picking) return;
    _picking = true;
    _noteFocus.unfocus();
    try {
      final paths = await chooseBookingPhotos(
        context,
        limit: _flow.photoRoom,
        picker: widget.photoPicker,
      );
      if (mounted) _flow.addPhotos(paths);
    } finally {
      _picking = false;
    }
  }

  void _toggle(String suggestion, int maxLength) {
    final next = toggleNoteSuggestion(_note.text, suggestion, maxLength);
    if (next == null) return;
    _note.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Future<void> _next(BookingFlowState flow) async {
    final next = flow.stepAfter(BookingStep.reason);
    if (next == null || _leaving) return;
    _leaving = true;
    _noteFocus.unfocus();
    pushBookingStep(context, next);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _leaving = false;
  }

  @override
  Widget build(BuildContext context) {
    final flow = context.watch<BookingFlowCubit>().state;
    final config =
        _flow.repository.cachedBootstrap?.config ?? BookingConfig();
    final required = flow.flow?.reasonRequired ?? config.reasonRequired;
    final missing = required && flow.note.trim().isEmpty;
    final suggestions = flow.specialty?.symptomSuggestions ?? const <String>[];
    return BookingScaffold(
      title: R.string.booking_reason_title.tr(),
      onBack: () => popBookingStep(context),
      onSupport: bookingHasSupport(config)
          ? () => showBookingSupportSheet(context, config: config)
          : null,
      bottom: BookingButton(
        label: flow.isUploadingPhotos
            ? R.string.booking_photo_uploading.tr()
            : R.string.text_continue.tr(),
        loading: flow.isUploadingPhotos,
        onPressed: missing ? null : () => _next(flow),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _noteFocus.unfocus,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _ChosenCard(flow: flow),
            const SizedBox(height: 12),
            BookingCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    R.string.booking_reason_question.tr(),
                    style: R.style.boldNormalStyle.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (required
                            ? R.string.booking_reason_required
                            : R.string.booking_reason_optional)
                        .tr(),
                    style: R.style.normalTextStyle.neutral3,
                  ),
                  const SizedBox(height: 12),
                  _NoteField(
                    controller: _note,
                    focusNode: _noteFocus,
                    maxLength: config.maxNoteLength,
                  ),
                  const SizedBox(height: 12),
                  BookingPhotoStrip(
                    photos: flow.photos,
                    maxPhotos: config.maxImages,
                    maxSizeMb: config.maxImageSizeMb,
                    canAdd: _flow.photoRoom > 0,
                    onAdd: _addPhotos,
                    onOpen: (p) =>
                        showBookingPhotoViewer(context, initialId: p.id),
                    onRetry: (p) => _flow.retryPhoto(p.id),
                    onRemove: (p) => _flow.removePhoto(p.id),
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      R.string.booking_reason_suggestions.tr(),
                      style: R.style.boldNormalStyle,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in suggestions)
                          _SuggestionChip(
                            label: s,
                            selected: noteHasSuggestion(flow.note, s),
                            onTap: () => _toggle(s, config.maxNoteLength),
                          ),
                      ],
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

/// What was picked so far: the branch offline, the doctor online.
class _ChosenCard extends StatelessWidget {
  const _ChosenCard({required this.flow});

  final BookingFlowState flow;

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.languageCode;
    final slot = flow.slot;
    final at = BookingTime.wall(slot?.startAt);
    final doctor = flow.doctor;
    final offline = flow.mode == BookingMode.offline;
    final place = flow.branch?.name ?? flow.clinic?.name ?? '';
    final doctorName =
        doctor?.nameForDisplay ?? R.string.booking_doctor_let_diab_desc.tr();
    final title = offline || doctor == null ? place : doctorName;
    final time = at == null
        ? ''
        : '${bookingTimeRange(slot?.startAt, slot?.endAt)} · '
            '${bookingFullDate(at, locale)}';
    final Widget leading = offline || doctor == null
        ? CircleAvatar(
            radius: 18,
            backgroundColor: R.color.accentColor,
            child: Icon(
              offline ? Icons.location_on : Icons.videocam,
              size: 20,
              color: R.color.white,
            ),
          )
        : BookingDoctorAvatar(doctor: doctor, size: 40);
    return BookingCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: R.style.boldNormalStyle.copyWith(fontSize: 15)),
                if (time.isNotEmpty)
                  Text(time, style: R.style.normalTextStyle.neutral3),
                if (offline && (doctor != null || flow.letDiabChoose))
                  Text(doctorName, style: R.style.normalTextStyle.neutral3),
              ],
            ),
          ),
          BookingEditButton(onPressed: () => restartBookingFromPlace(context)),
        ],
      ),
    );
  }
}

/// The note, its counter, and the red state at the limit (4g).
class _NoteField extends StatelessWidget {
  const _NoteField({
    required this.controller,
    required this.focusNode,
    required this.maxLength,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, field) {
        final length = value.text.characters.length;
        final full = length >= maxLength;
        final color = full ? R.color.attentionText : R.color.mainColor;
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            color: R.color.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field!,
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: full
                        ? Text(
                            R.string.booking_reason_full
                                .tr(args: ['$maxLength']),
                            style: R.style.smallTextStyle.copyWith(color: color),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Text(
                    '$length/$maxLength',
                    style: full
                        ? R.style.smallTextStyle.copyWith(color: color)
                        : R.style.smallTextStyle.neutral3,
                  ),
                ],
              ),
            ],
          ),
        );
      },
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        minLines: 5,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
        style: R.style.normalTextStyle,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: R.string.booking_reason_hint.tr(),
          hintStyle: R.style.normalTextStyle.neutral3,
          hintMaxLines: 2,
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(
      side: BorderSide(
          color: selected ? R.color.mainColor : R.color.color0xffDADEDF),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? R.color.backgroundColorNew : R.color.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
            child: Text(
              label,
              style: selected
                  ? R.style.boldNormalStyle
                      .copyWith(color: R.color.mainColor)
                  : R.style.normalTextStyle,
            ),
          ),
        ),
      ),
    );
  }
}
