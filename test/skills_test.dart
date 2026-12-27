import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/skills.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

LoggedSession _session(DateTime at, List<int> holds) => LoggedSession(at, 600, [
      LoggedExercise('l-sit-hold', 'L-Sit Hold', 'abdomen', [for (final s in holds) LoggedSet(0, 0, sec: s)]),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('step progress comes from the latest workout only', () {
    const target = StepTarget(3, 15);
    final old = _session(DateTime(2026, 1, 1), [20, 20, 20]);
    final recent = _session(DateTime(2026, 2, 1), [16, 15, 10]);
    final r = latestStep([recent, old], 'l-sit-hold', target, timed: true);
    expect(r.best, 16);
    expect(r.hit, 2);
  });

  test('a skill test is due after four weeks', () {
    final now = DateTime(2026, 3, 1);
    expect(testDue(const [], now), isTrue);
    expect(testDue([TestResult('l-sit-hold', now.subtract(const Duration(days: 27)), 10)], now), isFalse);
    expect(testDue([TestResult('l-sit-hold', now.subtract(const Duration(days: 28)), 10)], now), isTrue);
  });

  test('advice follows soreness', () {
    expect(sorenessAdvice(0, 0), isEmpty);
    expect(sorenessAdvice(2, 0).join(' '), contains('a third'));
  });

  test('records survive a save and load, with restored photo names', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.loadSkills(null);
    fit.setStepTarget('l-sit-hold', const StepTarget(4, 20));
    fit.addTestResult('l-sit-hold', 12);
    fit.addFlex(FlexEntry(FlexKind.pike, DateTime(2026, 1, 1), -4, 'old.jpg'));
    fit.logSoreness(1, 2);
    final saved = jsonDecode(jsonEncode(fit.skillsJson())) as Map<String, dynamic>;
    fit.loadSkills(saved, restored: {'old.jpg': 'new.jpg'});
    expect(fit.stepTargets['l-sit-hold']!.amount, 20);
    expect(fit.testResults.single.seconds, 12);
    expect(fit.flexLog.single.photo, 'new.jpg');
    expect(fit.flexLog.single.cm, -4);
    expect(fit.sorenessToday!.shoulder, 2);
    fit.loadSkills(null);
    expect(fit.flexLog, isEmpty);
  });
}
