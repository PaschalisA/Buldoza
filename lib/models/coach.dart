import 'workout.dart';

/// Every [kCoachEvery] workouts, look for exercises that have stopped moving.
const int kCoachEvery = 4;
const int kCoachAppearances = 3;
const int kCoachMaxTips = 3;

const String kCoachTitle = 'Coach check-in';
const String kCoachAllGood = 'Nothing has stalled. Keep doing what you are doing.';

enum CoachMeasure { seconds, reps, load }

class CoachTip {
  const CoachTip(this.id, this.name, this.measure, this.scores);

  final String id;
  final String name;
  final CoachMeasure measure;

  /// Best working set of each of the last sessions, oldest first (load is kg, estimated 1RM).
  final List<double> scores;

  String advice() => switch (measure) {
        CoachMeasure.seconds =>
          'Add one extra set at about 60% of your best hold, or try the easier step for longer holds.',
        CoachMeasure.reps => 'Add one set, or slow the lowering phase to 3 seconds on every rep.',
        CoachMeasure.load => 'Drop the weight about 10% and build back up with one extra rep per set.',
      };
}

/// Sessions counted at the last check-in: the newest multiple of [kCoachEvery].
int coachCheckpoint(int sessions) => sessions - sessions % kCoachEvery;

List<CoachTip> coachTips(List<LoggedSession> sessions, {bool Function(String id)? skip}) {
  final ordered = [...sessions]..sort((a, b) => a.date.compareTo(b.date));
  final seen = ordered.take(coachCheckpoint(ordered.length)).toList();
  if (seen.isEmpty) return const [];

  final history = <String, List<LoggedExercise>>{};
  for (final s in seen) {
    if (s.deload) continue;
    for (final e in s.exercises) {
      if (e.workingSets.isEmpty) continue;
      (history[e.id] ??= []).add(e);
    }
  }

  // Only exercises trained since the previous check-in are worth mentioning.
  final recent = {
    for (final s in seen.skip(seen.length - kCoachEvery))
      for (final e in s.exercises) e.id,
  };

  final tips = <CoachTip>[];
  for (final entry in history.entries) {
    final id = entry.key;
    if (!recent.contains(id) || (skip?.call(id) ?? false)) continue;
    if (entry.value.length < kCoachAppearances) continue;
    final last = entry.value.sublist(entry.value.length - kCoachAppearances);
    final sets = [for (final e in last) ...e.workingSets];
    final measure = sets.any((s) => (s.sec ?? 0) > 0)
        ? CoachMeasure.seconds
        : sets.any((s) => s.weight > 0)
            ? CoachMeasure.load
            : CoachMeasure.reps;
    double score(LoggedSet s) => switch (measure) {
          CoachMeasure.seconds => (s.sec ?? 0).toDouble(),
          CoachMeasure.load => s.oneRm,
          CoachMeasure.reps => s.reps.toDouble(),
        };
    final scores = [
      for (final e in last) e.workingSets.map(score).reduce((a, b) => a > b ? a : b),
    ];
    if (scores.first <= 0) continue;
    if (scores.skip(1).every((v) => v <= scores.first)) {
      tips.add(CoachTip(id, last.last.name, measure, scores));
    }
  }
  return tips.take(kCoachMaxTips).toList();
}
