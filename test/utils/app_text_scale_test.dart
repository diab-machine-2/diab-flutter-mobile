import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/utils/app_text_scale.dart';

// AppTextScale replaces a MediaQuery copied in MaterialApp.builder. That copy
// froze at app start because PiPMaterialApp's MovableOverlay keeps the first
// widget the builder returns: viewInsets stayed 0, so no screen resized for
// the keyboard (e.g. the weight note field was covered).

void main() {
  testWidgets('a reused instance still follows the keyboard inset',
      (tester) async {
    double? seenInset;
    // One instance, as MovableOverlay reuses it across rebuilds.
    final scaled = AppTextScale(
      child: Builder(builder: (context) {
        seenInset = MediaQuery.viewInsetsOf(context).bottom;
        return const SizedBox();
      }),
    );

    await tester.pumpWidget(
        MediaQuery(data: const MediaQueryData(), child: scaled));
    expect(seenInset, 0);

    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(viewInsets: EdgeInsets.only(bottom: 336)),
      child: scaled,
    ));
    expect(seenInset, 336);
  });

  testWidgets('caps the system text scale at kMaxAppTextScale',
      (tester) async {
    late TextScaler seen;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
      child: AppTextScale(
        child: Builder(builder: (context) {
          seen = MediaQuery.textScalerOf(context);
          return const SizedBox();
        }),
      ),
    ));
    expect(seen.scale(10), 10 * kMaxAppTextScale);
  });
}
