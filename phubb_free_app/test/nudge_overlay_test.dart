import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phubb_free_app/data/phub_event.dart';
import 'package:phubb_free_app/labels/label_collector.dart';
import 'package:phubb_free_app/labels/label_record.dart';
import 'package:phubb_free_app/labels/label_store.dart';
import 'package:phubb_free_app/services/nudge_service.dart';
import 'package:phubb_free_app/state/settings_controller.dart';
import 'package:phubb_free_app/widgets/nudge_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ZeroRandom implements Random {
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
  @override
  int nextInt(int max) => 0;
}

PhubEvent _event({bool flagged = false}) => PhubEvent(
  id: 'e',
  type: PhubEventType.unlock,
  timestamp: DateTime(2026, 12, 4, 14),
  appName: 'Chat',
  proximity: ProximityState.near,
  phubScore: 0.9,
  flagged: flagged,
  modelFeatures: const [5, 0, 3, 12, 10, 14, 4, 0],
);

void main() {
  late LabelStore store;
  late LabelCollector labels;
  late NudgeService nudge;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = LabelStore(null); // in memory
    labels = LabelCollector(store: store, random: _ZeroRandom());
    nudge = NudgeService();
  });

  Widget app() => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: nudge),
      ChangeNotifierProvider.value(value: labels),
    ],
    child: const MaterialApp(home: NudgeOverlay(child: SizedBox.expand())),
  );

  void checkIn() => labels.onEvent(
    event: _event(),
    nudgeDelivered: false,
    threshold: 0.5,
    checkInsEnabled: true,
    quietHours: false,
  );

  testWidgets('check-in card records the tapped answer', (tester) async {
    await tester.pumpWidget(app());
    checkIn();
    await tester.pumpAndSettle();

    expect(find.text('QUICK CHECK-IN'), findsOneWidget);
    await tester.tap(find.text("No, it's fine"));
    await tester.pumpAndSettle();

    expect(labels.pending, isNull);
    expect(store.records.single.prompt, LabelPrompt.checkIn);
    expect(store.records.single.label, 0);
  });

  testWidgets('check-in close button records ignored', (tester) async {
    await tester.pumpWidget(app());
    checkIn();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Not now'));
    await tester.pumpAndSettle();

    expect(store.records.single.answer, LabelAnswer.ignored);
  });

  testWidgets('nudge banner shows feedback buttons and records Fair', (
    tester,
  ) async {
    final settings = SettingsController();
    // Keep quiet hours away from the current wall-clock time.
    final h = DateTime.now().hour;
    await settings.setQuietHours(
      TimeOfDay(hour: (h + 2) % 24, minute: 0),
      TimeOfDay(hour: (h + 3) % 24, minute: 0),
    );
    await tester.pumpWidget(app());

    final event = _event(flagged: true);
    final delivered = nudge.evaluate(
      event: event,
      probability: 0.9,
      settings: settings,
    );
    expect(delivered, isTrue);
    labels.onEvent(
      event: event,
      nudgeDelivered: true,
      threshold: 0.5,
      checkInsEnabled: true,
      quietHours: false,
    );
    await tester.pumpAndSettle();

    expect(find.text('Fair'), findsOneWidget);
    await tester.tap(find.text('Fair'));
    await tester.pumpAndSettle();

    expect(nudge.overlayVisible, isFalse);
    expect(store.records.single.prompt, LabelPrompt.nudge);
    expect(store.records.single.label, 1);

    // Let the haptic delay and overlay timers finish.
    await tester.pump(const Duration(seconds: 11));
  });

  tearDown(() {
    labels.dispose();
    nudge.dispose();
    store.dispose();
  });
}
