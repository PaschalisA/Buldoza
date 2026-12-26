import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/coach.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

class CoachCard extends StatelessWidget {
  const CoachCard({super.key});

  static bool get due => fit.sessions.length >= kCoachEvery;

  String _value(CoachTip tip, double v) => switch (tip.measure) {
        CoachMeasure.seconds => '${v.round()} s',
        CoachMeasure.reps => '${v.round()} reps',
        CoachMeasure.load => fit.isLb ? '${(v * 2.20462).round()} lb' : '${v.round()} kg',
      };

  @override
  Widget build(BuildContext context) {
    final gc = context.gc;
    final tips = coachTips(fit.sessions, skip: fit.isAssisted);
    final muted = AppTheme.f(12.5, weight: FontWeight.w500, color: gc.textSecondary, height: 1.4);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(kCoachTitle, style: AppTheme.f(16, weight: FontWeight.w800, color: gc.accent)),
        const SizedBox(height: 6),
        if (tips.isEmpty) Text(kCoachAllGood, style: muted),
        for (final tip in tips) ...[
          const SizedBox(height: 8),
          Text(t.catalogName(tip.id, tip.name), style: AppTheme.f(14, weight: FontWeight.w700, color: gc.text)),
          Text('Last ${tip.scores.length}: ${tip.scores.map((v) => _value(tip, v)).join(' → ')}', style: muted),
          Text(tip.advice(), style: muted),
        ],
      ]),
    );
  }
}
