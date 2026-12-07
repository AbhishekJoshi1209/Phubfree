import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../labels/label_collector.dart';
import '../labels/label_record.dart';
import '../services/nudge_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Slide-down banners shown over every tab:
/// * the nudge, when [NudgeService] fires one, with feedback buttons;
/// * an occasional check-in question from [LabelCollector].
///
/// Both close on their own after a few seconds or when tapped.
class NudgeOverlay extends StatelessWidget {
  final Widget child;

  const NudgeOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final nudge = context.watch<NudgeService>();
    final labels = context.watch<LabelCollector>();
    final pending = labels.pending;
    final top = MediaQuery.of(context).padding.top;
    final hidden = -(260 + top);

    final nudgeVisible = nudge.overlayVisible;
    final askNudgeFeedback = nudgeVisible && pending?.kind == LabelPrompt.nudge;
    final checkInVisible =
        !nudgeVisible && pending?.kind == LabelPrompt.checkIn;

    void closeNudge() {
      nudge.dismissOverlay();
      if (askNudgeFeedback) labels.dismiss();
    }

    void answerNudge(LabelAnswer a) {
      labels.answer(a);
      nudge.dismissOverlay();
    }

    return Stack(
      children: [
        child,
        AnimatedPositioned(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          top: nudgeVisible ? top + AppSpacing.md : hidden,
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          child: GestureDetector(
            onTap: closeNudge,
            onVerticalDragEnd: (_) => closeNudge(),
            child: _NudgeBanner(
              message: nudge.overlayMessage,
              visible: nudgeVisible,
              onAnswer: askNudgeFeedback ? answerNudge : null,
            ),
          ),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          top: checkInVisible ? top + AppSpacing.md : hidden,
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          child: GestureDetector(
            onVerticalDragEnd: (_) => labels.dismiss(),
            child: _CheckInCard(
              visible: checkInVisible,
              onAnswer: labels.answer,
              onClose: labels.dismiss,
            ),
          ),
        ),
      ],
    );
  }
}

class _NudgeBanner extends StatelessWidget {
  final String message;
  final bool visible;

  /// Feedback callback; null hides the buttons.
  final ValueChanged<LabelAnswer>? onAnswer;

  const _NudgeBanner({
    required this.message,
    required this.visible,
    required this.onAnswer,
  });

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    final fg = AppColors.onAccent(b);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: visible ? 1.0 : 0.0,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.md,
          ),
          decoration: BoxDecoration(
            // Glassmorphic card with accent tint.
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.accent(b).withValues(alpha: 0.92),
                AppColors.accent(b).withValues(alpha: 0.80),
              ],
            ),
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent(b).withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // Pulse dot.
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: fg,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: fg.withValues(alpha: 0.5),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      message,
                      style: AppTextStyles.body(fg)
                          .copyWith(fontWeight: FontWeight.w500, height: 1.35),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    Icons.close_rounded,
                    color: fg.withValues(alpha: 0.7),
                    size: 18,
                  ),
                ],
              ),
              if (onAnswer != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _AnswerRow(
                  color: fg,
                  onAnswer: onAnswer!,
                  answers: const [
                    (LabelAnswer.phubbing, 'Fair'),
                    (LabelAnswer.fine, 'It was fine'),
                    (LabelAnswer.alone, "I'm alone"),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckInCard extends StatelessWidget {
  final bool visible;
  final ValueChanged<LabelAnswer> onAnswer;
  final VoidCallback onClose;

  const _CheckInCard({
    required this.visible,
    required this.onAnswer,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: visible ? 1.0 : 0.0,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface(b),
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(
              color: AppColors.border(b),
              width: AppSpacing.border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'QUICK CHECK-IN',
                      style: AppTextStyles.labelSmall(AppColors.accent(b)),
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    tooltip: 'Not now',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.textSecondary(b),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: Text(
                  'Someone seems to be nearby. Is this phone use taking you '
                  'away from them?',
                  style: AppTextStyles.body(AppColors.textPrimary(b))
                      .copyWith(height: 1.35),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _AnswerRow(
                color: AppColors.accent(b),
                onAnswer: onAnswer,
                answers: const [
                  (LabelAnswer.phubbing, 'Yes, a bit'),
                  (LabelAnswer.fine, "No, it's fine"),
                  (LabelAnswer.alone, "I'm alone"),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: Text(
                  'Your answer stays on this phone and helps the app learn.',
                  style: AppTextStyles.bodySmall(AppColors.textSecondary(b)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  final Color color;
  final ValueChanged<LabelAnswer> onAnswer;
  final List<(LabelAnswer, String)> answers;

  const _AnswerRow({
    required this.color,
    required this.onAnswer,
    required this.answers,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      children: [
        for (final (answer, text) in answers)
          TextButton(
            onPressed: () => onAnswer(answer),
            style: TextButton.styleFrom(
              foregroundColor: color,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            ),
            child: Text(text, style: AppTextStyles.label(color)),
          ),
      ],
    );
  }
}
