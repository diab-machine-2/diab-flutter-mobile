import 'package:flutter/widgets.dart';

/// Largest system font scale the app follows. Android's top settings (1.8 /
/// 2.0, often picked by older users) together with a large display size
/// pushed buttons and whole options off screen (e.g. "Nhập thủ công" in the
/// input-method sheets). 1.5 still gives clearly bigger text than default.
const double kMaxAppTextScale = 1.5;

/// The system [scaler], capped at [kMaxAppTextScale]. Smaller-than-default
/// settings are left untouched.
TextScaler appTextScaler(TextScaler scaler) =>
    scaler.clamp(maxScaleFactor: kMaxAppTextScale);

/// Applies [appTextScaler] to the [MediaQuery] above it, re-read on every
/// build so keyboard insets, padding, size etc. stay live.
///
/// Don't copy `MediaQuery.of(context)` in `MaterialApp.builder` and wrap the
/// child in a `MediaQuery` built there: `PiPMaterialApp`'s `MovableOverlay`
/// (flutter_in_app_pip 1.7.3) keeps the first widget the builder returned
/// and never swaps in later ones, so that copied data froze at app start
/// (viewInsets 0 forever → no screen resized for the keyboard). This widget
/// depends on the ancestor `MediaQuery` itself, so it rebuilds even when the
/// same instance is reused.
class AppTextScale extends StatelessWidget {
  const AppTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(textScaler: appTextScaler(data.textScaler)),
      child: child,
    );
  }
}
