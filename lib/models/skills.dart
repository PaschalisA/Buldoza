import 'workout.dart';

/// Step-up targets, skill tests, flexibility and soreness records.

const String kSkillsTitle = 'Skills and mobility';
const String kSkillsNoSteps = 'Add a calisthenics programme from Routines to track its steps here.';
const String kSkillsTestDue = 'Due now. Warm up, then hold each one once for as long as your form lasts.';
const String kSkillsAddPhoto = 'Add a photo?';
const String kSkillsCamera = 'Take a photo';
const String kSkillsGallery = 'Choose from gallery';
const String kSkillsNoPhoto = 'No photo';
const String kSorenessTitle = 'Wrists and shoulders today';
const String kSorenessFine = 'All good. Train as planned.';

class StepTarget {
  const StepTarget(this.sets, this.amount);

  /// Sets to complete, and the seconds or reps each one needs.
  final int sets;
  final int amount;

  Map<String, dynamic> toJson() => {'s': sets, 'a': amount};

  static StepTarget? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = (j['s'] as num?)?.toInt() ?? 0, a = (j['a'] as num?)?.toInt() ?? 0;
    return s > 0 && a > 0 ? StepTarget(s, a) : null;
  }
}

/// Longer holds for the easy supports, shorter ones for the hard shapes.
const Set<String> kLongHolds = {'wall-handstand-hold', 'hollow-body-hold', 'parallel-bar-support-hold'};

StepTarget defaultTarget(String exId, {required bool timed}) =>
    timed ? StepTarget(3, kLongHolds.contains(exId) ? 30 : 15) : const StepTarget(3, 8);

int _value(LoggedSet s, bool timed) => timed ? (s.sec ?? 0) : s.reps;

/// Best set in the most recent workout that had this exercise, and how many sets
/// there reached the target.
({int best, int hit}) latestStep(
    Iterable<LoggedSession> sessions, String exId, StepTarget target, {required bool timed}) {
  DateTime? when;
  var best = 0, hit = 0;
  for (final s in sessions) {
    if (when != null && !s.date.isAfter(when)) continue;
    final sets = [
      for (final e in s.exercises)
        if (e.id == exId) ...e.workingSets,
    ];
    if (sets.isEmpty) continue;
    when = s.date;
    best = 0;
    hit = 0;
    for (final set in sets) {
      final v = _value(set, timed);
      if (v > best) best = v;
      if (v >= target.amount) hit++;
    }
  }
  return (best: best, hit: hit);
}

class SkillTest {
  const SkillTest(this.id, this.name, this.target);
  final String id;
  final String name;

  /// Default goal in seconds.
  final int target;
}

const List<SkillTest> kSkillTests = [
  SkillTest('l-sit-hold', 'L-sit', 30),
  SkillTest('wall-handstand-hold', 'Wall handstand', 60),
  SkillTest('hollow-body-hold', 'Hollow hold', 60),
];

const int kTestEveryDays = 28;

class TestResult {
  const TestResult(this.test, this.date, this.seconds);
  final String test;
  final DateTime date;
  final int seconds;

  Map<String, dynamic> toJson() => {'t': test, 'd': date.toIso8601String(), 's': seconds};

  static TestResult? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = DateTime.tryParse('${j['d']}'), s = (j['s'] as num?)?.toInt();
    return j['t'] is String && d != null && s != null && s > 0 ? TestResult(j['t'] as String, d, s) : null;
  }
}

bool testDue(List<TestResult> results, DateTime now) {
  if (results.isEmpty) return true;
  final last = results.map((r) => r.date).reduce((a, b) => a.isAfter(b) ? a : b);
  return now.difference(last).inDays >= kTestEveryDays;
}

enum FlexKind {
  pike('Pike reach', 'Fingertips past your toes (minus if short)', true),
  straddle('Straddle width', 'Distance between your heels', true),
  pancake('Pancake', 'Chest height above the floor', false);

  const FlexKind(this.label, this.how, this.higherIsBetter);
  final String label;
  final String how;
  final bool higherIsBetter;
}

class FlexEntry {
  const FlexEntry(this.kind, this.date, this.cm, [this.photo = '']);
  final FlexKind kind;
  final DateTime date;
  final double cm;
  final String photo;

  FlexEntry withPhoto(String p) => FlexEntry(kind, date, cm, p);

  Map<String, dynamic> toJson() =>
      {'k': kind.name, 'd': date.toIso8601String(), 'cm': cm, if (photo.isNotEmpty) 'p': photo};

  static FlexEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = FlexKind.values.asNameMap()[j['k']];
    final d = DateTime.tryParse('${j['d']}'), cm = (j['cm'] as num?)?.toDouble();
    final p = j['p'];
    return k != null && d != null && cm != null ? FlexEntry(k, d, cm, p is String ? p : '') : null;
  }
}

/// 0 fine, 1 a bit sore, 2 sore.
class Soreness {
  const Soreness(this.date, this.wrist, this.shoulder);
  final DateTime date;
  final int wrist;
  final int shoulder;

  Map<String, dynamic> toJson() => {'d': date.toIso8601String(), 'w': wrist, 's': shoulder};

  static Soreness? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = DateTime.tryParse('${j['d']}');
    int level(Object? v) => v is num ? v.toInt().clamp(0, 2) : 0;
    return d == null ? null : Soreness(d, level(j['w']), level(j['s']));
  }
}

List<String> sorenessAdvice(int wrist, int shoulder) => [
      if (wrist == 1) 'Wrists a bit sore: do an extra round of wrist prep before any support work.',
      if (wrist == 2)
        'Wrists sore: extra wrist prep, cut hold times by about a third, and use parallettes to keep wrists straight.',
      if (shoulder == 1) 'Shoulders a bit sore: add easy scapular pulls and warm up longer.',
      if (shoulder == 2) 'Shoulders sore: cut hold times by about a third and leave out presses and planche work.',
      if (wrist == 2 || shoulder == 2) 'If pain is sharp or lasts more than a few days, have it checked.',
    ];

/// Exercises that load the wrists and shoulders enough to ask how they feel.
const Set<String> kSupportSkills = {
  'wrist-prep', 'l-sit-hold', 'parallel-bar-support-hold', 'uWpxD4v', 'rNGclsi', 'pike-push-up',
  'feet-elevated-pike-push-up', 'wall-walk', 'wall-handstand-hold', 'freestanding-handstand',
  'wall-handstand-push-up', 'handstand-push-up', 'planche-lean', 'frog-stand', 'tuck-planche',
  'adv-tuck-planche', 'straddle-planche', 'full-planche', 'tuck-front-lever', 'adv-tuck-front-lever',
  'one-leg-front-lever', 'straddle-front-lever', 'full-front-lever', 'high-pull-up', 'band-muscle-up',
  'bar-muscle-up',
};
