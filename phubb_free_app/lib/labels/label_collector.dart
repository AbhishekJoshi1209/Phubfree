import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/phub_event.dart';
import 'check_in_policy.dart';
import 'label_record.dart';
import 'label_store.dart';

/// A question currently on screen.
class PendingPrompt {
  final LabelPrompt kind;
  final PhubEvent event;
  final double threshold;
  final DateTime shownAt;

  const PendingPrompt({
    required this.kind,
    required this.event,
    required this.threshold,
    required this.shownAt,
  });
}

/// Turns nudges and occasional check-ins into labelled training rows.
///
/// Call [onEvent] for every scored event after the nudge decision. The UI
/// shows [pending] and calls [answer] or [dismiss]. Every prompt ends as one
/// [LabelRecord] in the [LabelStore], including ignored ones.
class LabelCollector extends ChangeNotifier {
  LabelCollector({
    required this.store,
    this.policy = const CheckInPolicy(),
    this.nudgeTimeout = const Duration(seconds: 10),
    this.checkInTimeout = const Duration(seconds: 20),
    Random? random,
    DateTime Function()? clock,
  }) : _random = random ?? Random(),
       _clock = clock ?? DateTime.now;

  final LabelStore store;
  final CheckInPolicy policy;

  /// How long a prompt waits for an answer before it counts as ignored.
  final Duration nudgeTimeout;
  final Duration checkInTimeout;

  final Random _random;
  final DateTime Function() _clock;

  PendingPrompt? _pending;
  PendingPrompt? get pending => _pending;
  Timer? _timeout;

  /// Handles one scored event. Shows nudge feedback if a nudge was just
  /// delivered for it, otherwise maybe a check-in.
  void onEvent({
    required PhubEvent event,
    required bool nudgeDelivered,
    required double threshold,
    required bool checkInsEnabled,
    required bool quietHours,
  }) {
    if (nudgeDelivered) {
      if (event.modelFeatures != null) {
        _show(LabelPrompt.nudge, event, threshold, nudgeTimeout);
      }
      return;
    }
    if (_pending != null) return;

    final now = _clock();
    final ask = policy.shouldAsk(
      event: event,
      enabled: checkInsEnabled,
      nudgeDelivered: false,
      quietHours: quietHours,
      previousCheckIns: store.records
          .where((r) => r.prompt == LabelPrompt.checkIn)
          .map((r) => r.promptedAt),
      now: now,
      roll: _random.nextDouble(),
    );
    if (ask) _show(LabelPrompt.checkIn, event, threshold, checkInTimeout);
  }

  void _show(
    LabelPrompt kind,
    PhubEvent event,
    double threshold,
    Duration timeout,
  ) {
    // A new prompt replaces an unanswered one; that one counts as ignored.
    if (_pending != null) _finish(LabelAnswer.ignored);
    _pending = PendingPrompt(
      kind: kind,
      event: event,
      threshold: threshold,
      shownAt: _clock(),
    );
    _timeout = Timer(timeout, dismiss);
    notifyListeners();
  }

  /// Records the user's answer to the current prompt.
  Future<void> answer(LabelAnswer answer) => _finish(answer);

  /// Closes the current prompt without an answer.
  Future<void> dismiss() => _finish(LabelAnswer.ignored);

  Future<void> _finish(LabelAnswer answer) {
    final p = _pending;
    if (p == null) return Future.value();
    _pending = null;
    _timeout?.cancel();
    _timeout = null;
    notifyListeners();
    final e = p.event;
    return store.add(
      LabelRecord(
        promptedAt: p.shownAt,
        answeredAt: answer == LabelAnswer.ignored ? null : _clock(),
        prompt: p.kind,
        answer: answer,
        eventAt: e.timestamp,
        eventType: e.type,
        appPackage: e.appPackage,
        proximity: e.proximity,
        rssi: e.rssi,
        score: e.phubScore,
        threshold: p.threshold,
        features: e.modelFeatures!,
      ),
    );
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }
}
