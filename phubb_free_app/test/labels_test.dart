import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:phubb_free_app/data/phub_event.dart';
import 'package:phubb_free_app/labels/check_in_policy.dart';
import 'package:phubb_free_app/labels/label_collector.dart';
import 'package:phubb_free_app/labels/label_record.dart';
import 'package:phubb_free_app/labels/label_store.dart';
import 'package:phubb_free_app/services/phub_inference_service.dart';

/// Random whose nextDouble() always returns [value].
class _FixedRandom implements Random {
  _FixedRandom(this.value);
  double value;
  @override
  double nextDouble() => value;
  @override
  bool nextBool() => value < 0.5;
  @override
  int nextInt(int max) => (value * max).floor();
}

final _t = DateTime(2026, 12, 4, 14);
const _features = [5.0, 0.0, 3.0, 12.0, 10.0, 14.0, 4.0, 0.0];

PhubEvent _event({
  ProximityState proximity = ProximityState.near,
  PhubEventType type = PhubEventType.unlock,
  DateTime? at,
  List<double>? features = _features,
}) => PhubEvent(
  id: 'e',
  type: type,
  timestamp: at ?? _t,
  appPackage: 'com.example.chat',
  proximity: proximity,
  rssi: -60,
  phubScore: 0.42,
  modelFeatures: features,
);

LabelRecord _record({
  LabelPrompt prompt = LabelPrompt.checkIn,
  LabelAnswer answer = LabelAnswer.phubbing,
  DateTime? at,
}) => LabelRecord(
  promptedAt: at ?? _t,
  answeredAt: answer == LabelAnswer.ignored ? null : (at ?? _t),
  prompt: prompt,
  answer: answer,
  eventAt: at ?? _t,
  eventType: PhubEventType.unlock,
  appPackage: 'com.example.chat',
  proximity: ProximityState.near,
  rssi: -60,
  score: 0.42,
  threshold: 0.5,
  features: _features,
);

void main() {
  late Directory tmp;
  late LabelStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('labels_test');
    store = LabelStore(File('${tmp.path}/labels.jsonl'));
  });

  tearDown(() async {
    await store.flush();
    store.dispose();
    await tmp.delete(recursive: true);
  });

  group('LabelRecord', () {
    test('maps answers to training labels', () {
      expect(_record(answer: LabelAnswer.phubbing).label, 1);
      expect(_record(answer: LabelAnswer.fine).label, 0);
      expect(_record(answer: LabelAnswer.alone).label, isNull);
      expect(_record(answer: LabelAnswer.ignored).label, isNull);
    });

    test('survives a JSON round trip', () {
      final r = _record(answer: LabelAnswer.ignored);
      final back = LabelRecord.fromJson(r.toJson());
      expect(back.toJson(), r.toJson());
      expect(back.answeredAt, isNull);
    });

    test('CSV header uses the training feature names and matches rows', () {
      final header = LabelRecord.csvHeader.split(',');
      expect(
        header.sublist(header.length - 8),
        PhubInferenceService.inputFeatureNames,
      );
      final row = _record().toCsvRow().split(',');
      expect(row.length, header.length);
      expect(row[header.indexOf('label')], '1');
      expect(row[header.indexOf('unlock_freq_1h')], '5.0');
    });
  });

  group('LabelStore', () {
    test('persists records and reloads them', () async {
      await store.add(_record());
      await store.add(_record(answer: LabelAnswer.fine));
      final reopened = LabelStore(File('${tmp.path}/labels.jsonl'));
      await reopened.load();
      expect(reopened.records.length, 2);
      expect(reopened.records.last.answer, LabelAnswer.fine);
      reopened.dispose();
    });

    test('skips a torn line instead of losing everything', () async {
      await store.add(_record());
      await File('${tmp.path}/labels.jsonl')
          .writeAsString('{"v":1,"prompt', mode: FileMode.append);
      await store.load();
      expect(store.records.length, 1);
    });

    test('works in memory when there is no file (web)', () async {
      final mem = LabelStore(null);
      await mem.add(_record());
      await mem.load();
      expect(mem.records, isEmpty, reason: 'nothing persisted to reload');
      await mem.add(_record());
      await mem.clear();
      expect(mem.records, isEmpty);
      mem.dispose();
    });

    test('clear removes the file', () async {
      await store.add(_record());
      await store.clear();
      expect(store.records, isEmpty);
      expect(File('${tmp.path}/labels.jsonl').existsSync(), isFalse);
    });

    test('counts answered and labelled rows separately', () async {
      await store.add(_record(answer: LabelAnswer.phubbing));
      await store.add(_record(answer: LabelAnswer.alone));
      await store.add(_record(answer: LabelAnswer.ignored));
      expect(store.answeredCount, 2);
      expect(store.labelledCount, 1);
    });

    test('exports a CSV with a header and one row per record', () async {
      await store.add(_record());
      final out = await store.exportCsv(dir: tmp);
      final lines = (await out.readAsString()).trim().split('\n');
      expect(lines.first, LabelRecord.csvHeader);
      expect(lines.length, 2);
    });
  });

  group('CheckInPolicy', () {
    const policy = CheckInPolicy();

    bool ask({
      PhubEvent? event,
      bool enabled = true,
      bool nudgeDelivered = false,
      bool quietHours = false,
      List<DateTime> previous = const [],
      double roll = 0.0,
    }) => policy.shouldAsk(
      event: event ?? _event(),
      enabled: enabled,
      nudgeDelivered: nudgeDelivered,
      quietHours: quietHours,
      previousCheckIns: previous,
      now: _t,
      roll: roll,
    );

    test('asks when someone is near and the user picked up the phone', () {
      expect(ask(), isTrue);
      expect(ask(event: _event(type: PhubEventType.appSwitch)), isTrue);
    });

    test('asks regardless of the model score', () {
      final lowScore = PhubEvent(
        id: 'e',
        type: PhubEventType.unlock,
        timestamp: _t,
        proximity: ProximityState.near,
        phubScore: 0.01,
        modelFeatures: _features,
      );
      expect(ask(event: lowScore), isTrue);
    });

    test('never asks when nobody is near or proximity is unknown', () {
      expect(ask(event: _event(proximity: ProximityState.notNear)), isFalse);
      expect(ask(event: _event(proximity: ProximityState.unknown)), isFalse);
    });

    test('ignores notifications and events without features', () {
      expect(ask(event: _event(type: PhubEventType.notification)), isFalse);
      expect(ask(event: _event(features: null)), isFalse);
    });

    test('respects the switch, quiet hours and a delivered nudge', () {
      expect(ask(enabled: false), isFalse);
      expect(ask(quietHours: true), isFalse);
      expect(ask(nudgeDelivered: true), isFalse);
    });

    test('keeps 45 minutes between check-ins', () {
      expect(
        ask(previous: [_t.subtract(const Duration(minutes: 30))]),
        isFalse,
      );
      expect(ask(previous: [_t.subtract(const Duration(minutes: 50))]), isTrue);
    });

    test('caps check-ins at 3 per day; yesterday does not count', () {
      final today = [
        for (final h in [8, 10, 12]) DateTime(2026, 12, 4, h),
      ];
      expect(ask(previous: today), isFalse);
      final yesterday = [
        for (final h in [8, 10, 12]) DateTime(2026, 12, 3, h),
      ];
      expect(ask(previous: yesterday), isTrue);
    });

    test('samples eligible events', () {
      expect(ask(roll: 0.34), isTrue);
      expect(ask(roll: 0.35), isFalse);
    });
  });

  group('LabelCollector', () {
    late _FixedRandom rng;
    late LabelCollector collector;

    setUp(() {
      rng = _FixedRandom(0.0);
      collector = LabelCollector(store: store, random: rng, clock: () => _t);
    });

    tearDown(() => collector.dispose());

    void send(PhubEvent e, {bool nudged = false, bool enabled = true}) =>
        collector.onEvent(
          event: e,
          nudgeDelivered: nudged,
          threshold: 0.5,
          checkInsEnabled: enabled,
          quietHours: false,
        );

    test(
      'a delivered nudge asks for feedback and records the answer',
      () async {
        send(_event(), nudged: true);
        expect(collector.pending?.kind, LabelPrompt.nudge);
        await collector.answer(LabelAnswer.phubbing);
        expect(collector.pending, isNull);
        final r = store.records.single;
        expect(r.prompt, LabelPrompt.nudge);
        expect(r.label, 1);
        expect(r.features, _features);
        expect(r.score, 0.42);
        expect(r.threshold, 0.5);
      },
    );

    test('nudge feedback is offered even with check-ins turned off', () {
      send(_event(), nudged: true, enabled: false);
      expect(collector.pending?.kind, LabelPrompt.nudge);
    });

    test(
      'an eligible event shows a check-in; closing records ignored',
      () async {
        send(_event());
        expect(collector.pending?.kind, LabelPrompt.checkIn);
        await collector.dismiss();
        expect(store.records.single.answer, LabelAnswer.ignored);
        expect(store.records.single.answeredAt, isNull);
      },
    );

    test('an unanswered prompt times out as ignored', () async {
      final quick = LabelCollector(
        store: store,
        random: rng,
        clock: () => _t,
        checkInTimeout: const Duration(milliseconds: 10),
      );
      quick.onEvent(
        event: _event(),
        nudgeDelivered: false,
        threshold: 0.5,
        checkInsEnabled: true,
        quietHours: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(quick.pending, isNull);
      expect(store.records.single.answer, LabelAnswer.ignored);
      quick.dispose();
    });

    test('earlier check-ins (even ignored) count towards the limits', () async {
      send(_event());
      await collector.dismiss();
      send(_event());
      expect(collector.pending, isNull, reason: 'within 45 min of the last');
    });

    test('a nudge replaces an open check-in, which counts as ignored', () {
      send(_event());
      send(_event(), nudged: true);
      expect(collector.pending?.kind, LabelPrompt.nudge);
      expect(store.records.single.prompt, LabelPrompt.checkIn);
      expect(store.records.single.answer, LabelAnswer.ignored);
    });

    test('no check-in when the sample roll misses', () {
      rng.value = 0.9;
      send(_event());
      expect(collector.pending, isNull);
    });
  });
}
