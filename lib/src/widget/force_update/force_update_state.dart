part of 'force_update_cubit.dart';

sealed class ForceUpdateState {
  const ForceUpdateState();
}

class ForceUpdateInitial extends ForceUpdateState {
  const ForceUpdateInitial();
}

/// Up to date, nothing configured, or the soft prompt is snoozed.
class ForceUpdateNotRequired extends ForceUpdateState {
  const ForceUpdateNotRequired();
}

/// Installed version is below the minimum (`MIN_*_STORE_VERSION`): blocking
/// popup, no dismiss path.
class ForceUpdateRequired extends ForceUpdateState {
  /// Minimum version configured in Remote Config, shown in the popup.
  final String requiredVersion;

  const ForceUpdateRequired(this.requiredVersion);
}

/// A newer store version (`*_STORE_VERSION`) exists: dismissible prompt.
class ForceUpdateRecommended extends ForceUpdateState {
  /// Latest store version configured in Remote Config, shown in the popup.
  final String recommendedVersion;

  const ForceUpdateRecommended(this.recommendedVersion);
}
