import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';

/// Centred "no data" message for KPI list screens, shown instead of a blank
/// page. Scrollable so a surrounding RefreshIndicator still works.
class ListEmptyState extends StatelessWidget {
  const ListEmptyState({super.key, this.message});

  /// Defaults to [R.string.no_data_available].
  final String? message;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                message ?? R.string.no_data_available.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: R.color.textDark,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
