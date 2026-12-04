import '../data/phub_event.dart';
import '../services/phub_inference_service.dart';

/// What asked the user for a label.
enum LabelPrompt {
  /// Feedback buttons on a nudge the app delivered.
  nudge,

  /// An occasional check-in while someone is near, asked whether or not the
  /// model scored the moment as phubbing, so the labels are not limited to
  /// the cases the current model already flags.
  checkIn,
}

/// The user's answer to a prompt.
enum LabelAnswer {
  /// "Yes, I was ignoring someone" / "Fair". Label 1.
  phubbing,

  /// "No, this phone use was fine". Label 0.
  fine,

  /// "I'm alone": Bluetooth reported someone near but nobody was with the
  /// user. No phubbing label; a false positive for the proximity detector.
  alone,

  /// The prompt timed out or was closed without an answer. No label; kept so
  /// response rates and selection bias can be measured.
  ignored,
}

/// One answered (or ignored) prompt, with the model inputs at that moment so
/// it can be used directly as a training or evaluation row.
class LabelRecord {
  final DateTime promptedAt;
  final DateTime? answeredAt;
  final LabelPrompt prompt;
  final LabelAnswer answer;

  /// The phone event that triggered the prompt.
  final DateTime eventAt;
  final PhubEventType eventType;
  final String appPackage;
  final ProximityState proximity;
  final int? rssi;

  /// Model probability for the window, and the flag threshold in force.
  final double? score;
  final double threshold;

  /// Raw (unscaled) model features, in [PhubInferenceService.inputFeatureNames]
  /// order.
  final List<double> features;

  const LabelRecord({
    required this.promptedAt,
    required this.answeredAt,
    required this.prompt,
    required this.answer,
    required this.eventAt,
    required this.eventType,
    required this.appPackage,
    required this.proximity,
    required this.rssi,
    required this.score,
    required this.threshold,
    required this.features,
  });

  /// Training label: 1 = phubbing, 0 = not phubbing, null = no label.
  int? get label => switch (answer) {
    LabelAnswer.phubbing => 1,
    LabelAnswer.fine => 0,
    LabelAnswer.alone || LabelAnswer.ignored => null,
  };

  bool get answered => answer != LabelAnswer.ignored;

  Map<String, Object?> toJson() => {
    'v': 1,
    'prompted_at_ms': promptedAt.millisecondsSinceEpoch,
    'answered_at_ms': answeredAt?.millisecondsSinceEpoch,
    'prompt': prompt.name,
    'answer': answer.name,
    'event_at_ms': eventAt.millisecondsSinceEpoch,
    'event_type': eventType.name,
    'app_package': appPackage,
    'proximity': proximity.name,
    'rssi': rssi,
    'score': score,
    'threshold': threshold,
    'features': features,
  };

  factory LabelRecord.fromJson(Map<String, Object?> j) {
    DateTime ms(Object? v) =>
        DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    return LabelRecord(
      promptedAt: ms(j['prompted_at_ms']),
      answeredAt: j['answered_at_ms'] == null ? null : ms(j['answered_at_ms']),
      prompt: LabelPrompt.values.byName(j['prompt'] as String),
      answer: LabelAnswer.values.byName(j['answer'] as String),
      eventAt: ms(j['event_at_ms']),
      eventType: PhubEventType.values.byName(j['event_type'] as String),
      appPackage: (j['app_package'] as String?) ?? '',
      proximity: ProximityState.values.byName(j['proximity'] as String),
      rssi: (j['rssi'] as num?)?.toInt(),
      score: (j['score'] as num?)?.toDouble(),
      threshold: (j['threshold'] as num).toDouble(),
      features: [for (final f in j['features'] as List) (f as num).toDouble()],
    );
  }

  // ── CSV ────────────────────────────────────────────────────────────

  static final csvHeader = [
    'prompted_at_ms',
    'answered_at_ms',
    'prompt',
    'answer',
    'label',
    'event_at_ms',
    'event_type',
    'app_package',
    'proximity',
    'rssi',
    'score',
    'threshold',
    ...PhubInferenceService.inputFeatureNames,
  ].join(',');

  String toCsvRow() => [
    promptedAt.millisecondsSinceEpoch,
    answeredAt?.millisecondsSinceEpoch ?? '',
    prompt.name,
    answer.name,
    label ?? '',
    eventAt.millisecondsSinceEpoch,
    eventType.name,
    appPackage.replaceAll(RegExp(r'[,"\r\n]'), ' '),
    proximity.name,
    rssi ?? '',
    score ?? '',
    threshold,
    ...features,
  ].join(',');
}
