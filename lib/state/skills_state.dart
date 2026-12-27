part of 'fit_state.dart';

mixin SkillsState on FitCore {
  final Map<String, StepTarget> stepTargets = {};
  final Map<String, int> testTargets = {};
  final List<TestResult> testResults = [];
  final List<FlexEntry> flexLog = [];
  final List<Soreness> sorenessLog = [];

  int testTargetOf(SkillTest s) => testTargets[s.id] ?? s.target;

  void _skillsChanged() {
    _persist();
    notifyListeners();
  }

  void setStepTarget(String exId, StepTarget target) {
    stepTargets[exId] = target;
    _skillsChanged();
  }

  void setTestTarget(String id, int seconds) {
    testTargets[id] = seconds;
    _skillsChanged();
  }

  void addTestResult(String id, int seconds, {DateTime? at}) {
    if (seconds <= 0) return;
    testResults.add(TestResult(id, at ?? DateTime.now(), seconds));
    _skillsChanged();
  }

  void addFlex(FlexEntry entry) {
    flexLog.add(entry);
    _skillsChanged();
  }

  void removeFlex(FlexEntry entry) {
    if (!flexLog.remove(entry)) return;
    if (entry.photo.isNotEmpty) MediaStore.delete(entry.photo);
    _skillsChanged();
  }

  Soreness? get sorenessToday {
    final now = DateTime.now();
    for (final s in sorenessLog.reversed) {
      if (s.date.year == now.year && s.date.month == now.month && s.date.day == now.day) return s;
    }
    return null;
  }

  void logSoreness(int wrist, int shoulder) {
    sorenessLog.add(Soreness(DateTime.now(), wrist, shoulder));
    if (sorenessLog.length > 200) sorenessLog.removeAt(0);
    _skillsChanged();
  }

  Map<String, dynamic> skillsJson() => {
        if (stepTargets.isNotEmpty) 'targets': stepTargets.map((k, v) => MapEntry(k, v.toJson())),
        if (testTargets.isNotEmpty) 'goals': testTargets,
        if (testResults.isNotEmpty) 'tests': testResults.map((r) => r.toJson()).toList(),
        if (flexLog.isNotEmpty) 'flex': flexLog.map((f) => f.toJson()).toList(),
        if (sorenessLog.isNotEmpty) 'sore': sorenessLog.map((s) => s.toJson()).toList(),
      };

  void loadSkills(Map<String, dynamic>? j, {Map<String, String>? restored}) {
    List<Object?> list(String k) => j?[k] is List ? j![k] as List : const [];
    stepTargets.clear();
    final targets = j?['targets'];
    if (targets is Map) {
      targets.forEach((k, v) {
        final t = StepTarget.fromJson(v);
        if (k is String && t != null) stepTargets[k] = t;
      });
    }
    testTargets.clear();
    final goals = j?['goals'];
    if (goals is Map) {
      goals.forEach((k, v) {
        if (k is String && v is num && v > 0) testTargets[k] = v.toInt();
      });
    }
    testResults
      ..clear()
      ..addAll(list('tests').map(TestResult.fromJson).nonNulls);
    flexLog
      ..clear()
      ..addAll(list('flex').map(FlexEntry.fromJson).nonNulls.map((f) {
        if (restored == null || f.photo.isEmpty) return f;
        return f.withPhoto(restored[f.photo] ?? '');
      }));
    sorenessLog
      ..clear()
      ..addAll(list('sore').map(Soreness.fromJson).nonNulls);
  }
}
