class HomeLocationHelper {
  /// Checks whether a given location string represents the "Home" moniker
  /// or matches the user's configured home address.
  static bool isHome(String? location, [String? configuredHomeAddress]) {
    if (location == null) return false;
    final trimmed = location.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.toLowerCase() == 'home') return true;
    if (configuredHomeAddress != null && configuredHomeAddress.trim().isNotEmpty) {
      if (trimmed.toLowerCase() == configuredHomeAddress.trim().toLowerCase()) {
        return true;
      }
    }
    return false;
  }

  /// Expands "Home" to the user's configured actual home address when preparing
  /// directions for Google Maps or external map applications.
  static String resolveLocationForDirections(
    String? location,
    String? configuredHomeAddress,
  ) {
    if (location == null) return '';
    final trimmed = location.trim();
    if (trimmed.isEmpty) return '';
    if (isHome(trimmed, configuredHomeAddress)) {
      if (configuredHomeAddress != null &&
          configuredHomeAddress.trim().isNotEmpty) {
        return configuredHomeAddress.trim();
      }
      return 'Home';
    }
    return trimmed;
  }

  /// Formats location for display in "Wake up at" and "Sleep at" headers/footers.
  /// If the location matches the configured home address or the "Home" moniker,
  /// returns "Home". Otherwise returns the location as-is.
  static String formatForDisplay(
    String? location,
    String? configuredHomeAddress,
  ) {
    if (location == null) return '';
    final trimmed = location.trim();
    if (trimmed.isEmpty) return '';
    if (isHome(trimmed, configuredHomeAddress)) {
      return 'Home';
    }
    return trimmed;
  }
}
