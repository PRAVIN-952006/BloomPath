import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Refresh the greeting at noon and 6 pm, and the schedule at local midnight.
/// A suspended app may miss a timer or resume in another time zone.
final dashboardTimeProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  final hour = switch (now.hour) {
    < 12 => 12,
    < 18 => 18,
    _ => 24,
  };
  final next = DateTime(now.year, now.month, now.day, hour);
  final timer = Timer(next.difference(now), ref.invalidateSelf);
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  ref.onDispose(lifecycle.dispose);
  return now;
});

enum CheckIn { pending, completed, skipped }

// Persisted tasks can share an ID, even in one phase. Only number repetitions
// of the same ID, so moving an unrelated task doesn't move its check-in.
typedef TaskKey = ({
  String uid,
  DateTime day,
  String pathway,
  int phase,
  String task,
  int occurrence,
});

typedef DailyTask = ({TaskKey id, Task original, Task task, CheckIn status});

final dashboardProvider =
    NotifierProvider<DashboardNotifier, Map<TaskKey, DailyTask>>(
      DashboardNotifier.new,
    );

class DashboardNotifier extends Notifier<Map<TaskKey, DailyTask>> {
  @override
  Map<TaskKey, DailyTask> build() {
    final now = ref.watch(dashboardTimeProvider);
    final day = DateTime(now.year, now.month, now.day);
    final paths = ref.watch(roadmapProvider).activePathways;
    final previous = stateOrNull;
    final today = <TaskKey, DailyTask>{};
    for (final path in paths) {
      final phase = _currentPhase(path, day);
      if (phase == null) continue;
      final occurrences = <String, int>{};
      for (final task in phase.tasks) {
        final occurrence = occurrences.update(
          task.taskId,
          (count) => count + 1,
          ifAbsent: () => 0,
        );
        if (!_scheduled(task, day)) continue;
        final id = (
          uid: path.uid,
          day: day,
          pathway: path.id,
          phase: phase.phaseNumber,
          task: task.taskId,
          occurrence: occurrence,
        );

        // Reconcile from today's source list, never from yesterday's edits.
        final old = previous?[id];
        if (old != null && old.original == task) {
          today[id] = old;
          continue;
        }
        final at = task.completedAt?.toLocal();
        final done =
            task.isCompleted &&
            (at == null || DateTime(at.year, at.month, at.day) == day);
        today[id] = (
          id: id,
          original: task,
          task: task,
          status: done ? CheckIn.completed : CheckIn.pending,
        );
      }
    }
    return Map.unmodifiable(today);
  }

  void toggle(DailyTask item) => _update(
    item,
    status: item.status == CheckIn.pending
        ? CheckIn.completed
        : CheckIn.pending,
  );

  void skip(DailyTask item) => _update(
    item,
    status: item.status == CheckIn.skipped ? CheckIn.pending : CheckIn.skipped,
  );

  bool edit(DailyTask item, Task preview) => _update(item, task: preview);

  bool _update(DailyTask item, {Task? task, CheckIn? status}) {
    // A modal may return after a refresh, account change or midnight.
    if (state[item.id] != item) return false;
    state = Map.unmodifiable({
      ...state,
      item.id: (
        id: item.id,
        original: item.original,
        task: task ?? item.task,
        status: status ?? item.status,
      ),
    });
    return true;
  }
}

bool _scheduled(Task task, DateTime day) {
  const weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  return task.dayOfWeek.isEmpty ||
      task.dayOfWeek.any(
        (name) =>
            name.trim().toLowerCase().startsWith(weekdays[day.weekday - 1]),
      );
}

Phase? _currentPhase(PersistedPathway path, DateTime day) {
  final phases = path.roadmap.phases;
  if (phases.isEmpty) return null;
  // Count calendar days, including weeks with daylight saving changes.
  DateTime calendar(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final start = calendar(path.createdAt.toLocal());
  final days = calendar(day).difference(start).inDays;
  final week = math.max(0, days) ~/ 7 + 1;

  // Templates specify week ranges ("1-4"), durations, or just a plan
  // length. Spread unspecified phases evenly and keep the final one active
  // until the pathway itself is paused, archived or completed.
  var end = 0;
  for (final (index, phase) in phases.indexed) {
    final rangeEnd = int.tryParse(phase.weeks?.split('-').last.trim() ?? '');
    final remaining = path.roadmap.estimatedDurationWeeks - end;
    final fallback = (remaining / (phases.length - index)).ceil();
    end = rangeEnd ?? end + math.max(1, phase.durationWeeks ?? fallback);
    if (week <= end) return phase;
  }
  return phases.last;
}

class DailyProgress {
  DailyProgress(Iterable<DailyTask> tasks)
    : total = tasks.length,
      completed = tasks
          .where((item) => item.status == CheckIn.completed)
          .length,
      skipped = tasks.where((item) => item.status == CheckIn.skipped).length;

  final int total;
  final int completed;
  final int skipped;

  int get handled => completed + skipped;
  bool get allDone => total > 0 && handled == total;
  double get fraction => total == 0 ? 0 : handled / total;
  int get percent => allDone ? 100 : math.min(99, (fraction * 100).round());
}
