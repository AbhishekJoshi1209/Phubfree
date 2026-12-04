import '../data/phub_event.dart';

/// Limits that keep check-ins rare enough not to annoy.
class CheckInConfig {
  /// At most this many check-ins per calendar day (answered or not).
  final int maxPerDay;

  /// Minimum time between two check-ins.
  final Duration minGap;

  /// Chance of asking on an eligible event. Random sampling spreads the
  /// check-ins over the day instead of always taking the first moment.
  final double sampleRate;

  const CheckInConfig({
    this.maxPerDay = 3,
    this.minGap = const Duration(minutes: 45),
    this.sampleRate = 0.35,
  });
}

/// Decides whether to show a check-in for an event. Pure, so it is testable.
///
/// A check-in is only asked when someone is near and the user picked up the
/// phone themselves (unlock or app switch), regardless of the model score:
/// labels must also cover moments the model did *not* flag, or a model
/// trained on them could never learn what it is currently missing.
class CheckInPolicy {
  final CheckInConfig config;

  const CheckInPolicy([this.config = const CheckInConfig()]);

  bool shouldAsk({
    required PhubEvent event,
    required bool enabled,
    required bool nudgeDelivered,
    required bool quietHours,
    required Iterable<DateTime> previousCheckIns,
    required DateTime now,
    required double roll,
  }) {
    if (!enabled || nudgeDelivered || quietHours) return false;
    if (event.proximity != ProximityState.near) return false;
    if (event.type == PhubEventType.notification) return false;
    if (event.modelFeatures == null) return false;

    var today = 0;
    for (final t in previousCheckIns) {
      if (now.difference(t).abs() < config.minGap) return false;
      if (t.year == now.year && t.month == now.month && t.day == now.day) {
        today++;
      }
    }
    if (today >= config.maxPerDay) return false;

    return roll < config.sampleRate;
  }
}
