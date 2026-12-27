import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../models/exercise.dart';
import '../models/skills.dart';
import '../models/workout.dart';
import '../services/media_store.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/local_image.dart';
import '../widgets/ui_kit.dart';

/// One ladder step the person is on, in one of their routines.
typedef _Step = ({
  Routine routine,
  String slot,
  String id,
  String? next,
  StepTarget target,
  bool timed,
  int best,
  int hit,
});

List<_Step> _steps() {
  final out = <_Step>[];
  final seen = <String>{};
  for (final r in fit.routines) {
    for (final slot in r.exerciseIds) {
      final id = slotExercise(slot);
      if (fit.ladderIn(r, id) == null && fit.builtInLadder(id) == null) continue;
      final next = fit.nextStepIn(r, id);
      if (next == null || fit.exerciseById(id) == null || !seen.add(id)) continue;
      final timed = fit.isTimed(id);
      final target = fit.stepTargets[id] ?? defaultTarget(id, timed: timed);
      final last = latestStep(fit.sessions, id, target, timed: timed);
      out.add((
        routine: r,
        slot: slot,
        id: id,
        next: next,
        target: target,
        timed: timed,
        best: last.best,
        hit: last.hit,
      ));
    }
  }
  return out;
}

String _name(String id) {
  final ex = fit.exerciseById(id);
  return ex == null ? id : exerciseName(ex);
}

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

String _cm(double v) => '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)} cm';

TextStyle _title(GymColors gc) => AppTheme.f(15, weight: FontWeight.w800, color: gc.text);

TextStyle _muted(GymColors gc) => AppTheme.f(12.5, weight: FontWeight.w500, color: gc.textSecondary, height: 1.4);

Future<double?> _askNumber(BuildContext context, String title, {String initial = '', bool signed = false}) {
  var typed = initial;
  return showDialog<double>(
    context: context,
    builder: (dialog) {
      void done() => Navigator.of(dialog).pop(double.tryParse(typed.replaceAll(',', '.').trim()));
      return AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true, signed: signed),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(signed ? r'[-0-9.,]' : r'[0-9.,]'))],
          onChanged: (v) => typed = v,
          onFieldSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          TextButton(onPressed: done, child: Text(MaterialLocalizations.of(dialog).okButtonLabel)),
        ],
      );
    },
  );
}

/// Home screen entry.
class SkillsCard extends StatelessWidget {
  const SkillsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final gc = context.gc;
    final ready = _steps().where((s) => s.hit >= s.target.sets).length;
    final line = ready > 0
        ? '$ready ${ready == 1 ? 'step' : 'steps'} ready to move up'
        : testDue(fit.testResults, DateTime.now())
            ? 'Skill test due'
            : 'Targets, tests and flexibility';
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SkillsScreen())),
      child: SoftCard(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Icon(PhosphorIconsRegular.target, size: 24, color: gc.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Skills and mobility', style: _title(gc)),
              const SizedBox(height: 2),
              Text(line, style: _muted(gc)),
            ]),
          ),
          Icon(PhosphorIconsRegular.caretRight, size: 16, color: gc.textTertiary),
        ]),
      ),
    );
  }
}

class SkillsScreen extends StatelessWidget {
  const SkillsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gc = context.gc;
    return Scaffold(
      backgroundColor: gc.pageBg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: fit,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              ScreenHeader(title: 'Skills and mobility', onBack: () => Navigator.of(context).pop()),
              const SizedBox(height: 18),
              const SectionLabel('Step-up targets'),
              const SizedBox(height: 8),
              ..._targets(context, gc),
              const SizedBox(height: 22),
              const SectionLabel('Skill test'),
              const SizedBox(height: 8),
              ..._tests(context, gc),
              const SizedBox(height: 22),
              const SectionLabel('Flexibility'),
              const SizedBox(height: 8),
              ..._flex(context, gc),
              const SizedBox(height: 22),
              const SectionLabel('Wrists and shoulders'),
              const SizedBox(height: 8),
              const SorenessCard(always: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 10), child: SoftCard(padding: const EdgeInsets.all(16), child: child));

  List<Widget> _targets(BuildContext context, GymColors gc) {
    final steps = _steps();
    if (steps.isEmpty) {
      return [_card(Text('Add a calisthenics programme from Routines to track its steps here.', style: _muted(gc)))];
    }
    return [
      for (final s in steps)
        _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_name(s.id), style: _title(gc)),
          Text(s.routine.name, style: _muted(gc)),
          const SizedBox(height: 6),
          Text(
              'Target ${s.target.sets} × ${s.target.amount} ${s.timed ? 's' : 'reps'} · '
              'last workout: ${s.hit} of ${s.target.sets} sets, best ${s.best} ${s.timed ? 's' : 'reps'}',
              style: _muted(gc)),
          Wrap(spacing: 18, runSpacing: 6, children: [
            LinkButton('Change target', onTap: () => _editTarget(context, s), size: 12.5),
            if (s.hit >= s.target.sets)
              LinkButton('Move up to ${_name(s.next!)}', onTap: () => _moveUp(context, s), size: 12.5),
          ]),
        ])),
    ];
  }

  Future<void> _editTarget(BuildContext context, _Step s) async {
    final sets = await _askNumber(context, 'Sets', initial: '${s.target.sets}');
    if (sets == null || sets < 1 || !context.mounted) return;
    final amount = await _askNumber(context, s.timed ? 'Seconds per set' : 'Reps per set', initial: '${s.target.amount}');
    if (amount == null || amount < 1) return;
    fit.setStepTarget(s.id, StepTarget(sets.round(), amount.round()));
  }

  void _moveUp(BuildContext context, _Step s) {
    final done = fit.replaceRoutineExercise(s.routine.id, s.slot, s.next!);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(done == null
            ? '${_name(s.next!)} is already in this routine'
            : '${s.routine.name} now uses ${_name(s.next!)}')));
  }

  List<Widget> _tests(BuildContext context, GymColors gc) => [
        if (testDue(fit.testResults, DateTime.now()))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('Due now. Warm up, then hold each one once for as long as your form lasts.', style: _muted(gc)),
          ),
        for (final test in kSkillTests)
          () {
            final results = [for (final r in fit.testResults) if (r.test == test.id) r]
              ..sort((a, b) => b.date.compareTo(a.date));
            final goal = fit.testTargetOf(test);
            final best = results.fold<int>(0, (a, r) => r.seconds > a ? r.seconds : a);
            return _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(test.name, style: _title(gc)),
              Text('Target $goal s · best $best s', style: _muted(gc)),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: (best / goal).clamp(0.0, 1.0), color: gc.accent, backgroundColor: gc.bgRaised2, minHeight: 6),
              const SizedBox(height: 8),
              for (final r in results.take(4)) Text('${_date(r.date)}   ${r.seconds} s', style: _muted(gc)),
              Row(children: [
                LinkButton('Time it', onTap: () => _time(context, test), size: 12.5),
                const SizedBox(width: 18),
                LinkButton('Type result', onTap: () async {
                  final v = await _askNumber(context, '${test.name}: seconds held');
                  if (v != null) fit.addTestResult(test.id, v.round());
                }, size: 12.5),
                const Spacer(),
                LinkButton('Target', onTap: () async {
                  final v = await _askNumber(context, 'Target in seconds', initial: '$goal');
                  if (v != null && v >= 1) fit.setTestTarget(test.id, v.round());
                }, size: 12.5),
              ]),
            ]));
          }(),
      ];

  Future<void> _time(BuildContext context, SkillTest test) async {
    final seconds = await showDialog<int>(
        context: context, barrierDismissible: false, builder: (_) => _HoldTimer(test.name));
    if (seconds != null) fit.addTestResult(test.id, seconds);
  }

  List<Widget> _flex(BuildContext context, GymColors gc) => [
        for (final kind in FlexKind.values)
          () {
            final log = [for (final f in fit.flexLog) if (f.kind == kind) f]..sort((a, b) => a.date.compareTo(b.date));
            final change = log.length < 2 ? 0.0 : log.last.cm - log.first.cm;
            final better = kind.higherIsBetter ? change > 0 : change < 0;
            return _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(kind.label, style: _title(gc)),
              Text(kind.how, style: _muted(gc)),
              if (log.length > 1)
                Text('${change > 0 ? '+' : ''}${_cm(change)} since ${_date(log.first.date)}',
                    style: _muted(gc).copyWith(color: better ? gc.sage : gc.textSecondary)),
              for (final f in log.reversed.take(4)) _flexRow(context, gc, f),
              Align(
                alignment: Alignment.centerLeft,
                child: LinkButton('Add measurement', onTap: () => _addFlex(context, kind), size: 12.5),
              ),
            ]));
          }(),
      ];

  Widget _flexRow(BuildContext context, GymColors gc, FlexEntry f) {
    final path = f.photo.isEmpty ? null : MediaStore.pathFor(f.photo);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        if (path != null) ...[
          GestureDetector(
            onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(child: InteractiveViewer(child: Image(image: localImage(path))))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image(image: localImage(path), width: 48, height: 48, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(child: Text('${_date(f.date)}   ${_cm(f.cm)}', style: _muted(gc))),
        IconButton(
          tooltip: 'Delete',
          icon: Icon(PhosphorIconsRegular.trash, size: 16, color: gc.textTertiary),
          onPressed: () => fit.removeFlex(f),
        ),
      ]),
    );
  }

  Future<void> _addFlex(BuildContext context, FlexKind kind) async {
    final cm = await _askNumber(context, '${kind.label} in cm', signed: kind == FlexKind.pike);
    if (cm == null || !context.mounted) return;
    final source = await showDialog<ImageSource?>(
      context: context,
      builder: (dialog) => SimpleDialog(title: const Text('Add a photo?'), children: [
        SimpleDialogOption(
            onPressed: () => Navigator.of(dialog).pop(ImageSource.camera), child: const Text('Take a photo')),
        SimpleDialogOption(
            onPressed: () => Navigator.of(dialog).pop(ImageSource.gallery), child: const Text('Choose from gallery')),
        SimpleDialogOption(onPressed: () => Navigator.of(dialog).pop(), child: const Text('No photo')),
      ]),
    );
    var photo = '';
    if (source != null) {
      try {
        final shot = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
        if (shot != null) photo = await MediaStore.importFor('flex', shot.path) ?? '';
      } catch (_) {}
    }
    fit.addFlex(FlexEntry(kind, DateTime.now(), cm, photo));
  }
}

class _HoldTimer extends StatefulWidget {
  const _HoldTimer(this.name);
  final String name;

  @override
  State<_HoldTimer> createState() => _HoldTimerState();
}

class _HoldTimerState extends State<_HoldTimer> {
  /// Seconds counted down before the hold starts, so there is time to get set.
  static const _lead = 5;
  final _watch = Stopwatch();
  Timer? _tick;

  int get _elapsed => _watch.elapsed.inSeconds - _lead;

  void _start() {
    _watch.start();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_elapsed == 0) HapticFeedback.heavyImpact();
      setState(() {});
    });
    setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final running = _watch.isRunning;
    return AlertDialog(
      title: Text(widget.name),
      content: Text(
        !running ? 'Tap start, then get into position.' : (_elapsed < 0 ? 'Get set: ${-_elapsed}' : '$_elapsed s'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: running ? () => Navigator.of(context).pop(_elapsed > 0 ? _elapsed : null) : _start,
          child: Text(running ? 'Stop' : 'Start'),
        ),
      ],
    );
  }
}

/// Asks how wrists and shoulders feel. In a workout it shows only when the
/// session has support skills in it.
class SorenessCard extends StatefulWidget {
  const SorenessCard({super.key, this.always = false});
  final bool always;

  static bool get wanted => fit.session?.exercises.any((e) => kSupportSkills.contains(e.id)) ?? false;

  @override
  State<SorenessCard> createState() => _SorenessCardState();
}

class _SorenessCardState extends State<SorenessCard> {
  int _wrist = 0, _shoulder = 0;
  bool _again = false;

  Widget _pick(GymColors gc, String label, int value, ValueChanged<int> set) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          SizedBox(width: 82, child: Text(label, style: _muted(gc))),
          Expanded(
            child: Wrap(spacing: 6, children: [
              for (final (i, name) in const ['Fine', 'A bit sore', 'Sore'].indexed)
                ChoiceChip(
                  label: Text(name),
                  selected: value == i,
                  onSelected: (_) => setState(() => set(i)),
                ),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final gc = context.gc;
    final today = fit.sorenessToday;
    final ask = today == null || _again;
    final advice = today == null ? const <String>[] : sorenessAdvice(today.wrist, today.shoulder);
    final canPrep = !widget.always &&
        today != null &&
        today.wrist > 0 &&
        !(fit.session?.exercises.any((e) => e.id == 'wrist-prep') ?? true);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Wrists and shoulders today', style: _title(gc)),
        if (ask) ...[
          _pick(gc, 'Wrists', _wrist, (v) => _wrist = v),
          _pick(gc, 'Shoulders', _shoulder, (v) => _shoulder = v),
          Align(
            alignment: Alignment.centerRight,
            child: LinkButton('Save', onTap: () {
              setState(() => _again = false);
              fit.logSoreness(_wrist, _shoulder);
            }, size: 13),
          ),
        ] else ...[
          const SizedBox(height: 6),
          if (advice.isEmpty) Text('All good. Train as planned.', style: _muted(gc)),
          for (final line in advice) Text(line, style: _muted(gc)),
          Row(children: [
            if (canPrep) LinkButton('Add wrist prep', onTap: () => fit.addExerciseToSession('wrist-prep'), size: 12.5),
            const Spacer(),
            LinkButton('Change', onTap: () => setState(() => _again = true), size: 12.5),
          ]),
        ],
      ]),
    );
  }
}
