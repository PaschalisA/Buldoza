import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/coach.dart';
import 'package:gymmane/models/workout.dart';

LoggedSession _session(int day, int reps) => LoggedSession(DateTime(2026, 1, day), 600, [
      LoggedExercise('lBDjFxJ', 'Pull-up', 'back', [LoggedSet(reps, 0)]),
    ]);

void main() {
  test('no check-in before four workouts', () {
    expect(coachTips([for (var i = 1; i <= 3; i++) _session(i, 5)]), isEmpty);
  });

  test('flags a stalled exercise with its numbers', () {
    final tips = coachTips([for (var i = 1; i <= 4; i++) _session(i, 5)]);
    expect(tips.single.measure, CoachMeasure.reps);
    expect(tips.single.scores, [5, 5, 5]);
  });

  test('stays quiet when the exercise is improving', () {
    expect(coachTips([for (var i = 1; i <= 4; i++) _session(i, 4 + i)]), isEmpty);
  });
}
