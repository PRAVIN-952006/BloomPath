import 'package:bloompath/features/dashboard/dashboard_provider.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Roadmaps extends RoadmapNotifier {
  @override
  RoadmapState build() => const RoadmapState();

  void publish(List<PersistedPathway> paths) {
    state = RoadmapState(pathways: paths);
  }
}

void main() {
  final friday = DateTime(2027, 1, 1, 9);
  final clock = StateProvider((ref) => friday);
  const walk = Task(taskId: 'w', title: 'Walk');
  const stretch = Task(taskId: 's', title: 'Stretch');
  late ProviderContainer container;
  late _Roadmaps plans;
  late DashboardNotifier actions;

  PersistedPathway path(List<Task> tasks) => PersistedPathway(
    id: 'fitness',
    uid: 'sam',
    source: 'template',
    status: PathwayStatus.active,
    createdAt: friday,
    updatedAt: friday,
    roadmap: Roadmap(
      id: 'start',
      title: 'Getting started',
      estimatedDurationWeeks: 4,
      phases: [Phase(phaseNumber: 1, title: 'Begin', tasks: tasks)],
    ),
  );

  void publishTasks(List<Task> tasks) => plans.publish([path(tasks)]);
  List<DailyTask> today() => container.read(dashboardProvider).values.toList();
  void at(DateTime time) => container.read(clock.notifier).state = time;

  setUp(() {
    plans = _Roadmaps();
    container = ProviderContainer(
      overrides: [
        dashboardTimeProvider.overrideWith((ref) => ref.watch(clock)),
        roadmapProvider.overrideWith(() => plans),
      ],
    );
    addTearDown(container.dispose);
    container.listen(dashboardProvider, (_, _) {});
    actions = container.read(dashboardProvider.notifier);
  });

  test('uses explicit weekdays and leaves a rest day at zero', () {
    publishTasks([
      walk.copyWith(dayOfWeek: [' FRI ']),
      stretch.copyWith(dayOfWeek: ['Friday', 'Mon']),
    ]);
    expect(today(), hasLength(2));
    at(DateTime(2027, 1, 2));
    final rest = DailyProgress(today());
    expect(rest.total, 0);
    expect(rest.fraction, 0);
    expect(rest.percent, 0);
    expect(rest.allDone, isFalse);
    at(DateTime(2027, 1, 4));
    expect(today().single.task.title, stretch.title);
  });

  test('uses calendar weeks for ranges, durations and unmarked phases', () {
    final plan = path([walk]);
    const next = Phase(phaseNumber: 2, title: 'Build', tasks: [stretch]);
    void check(Phase first, int switchDay) {
      plans.publish([
        plan.copyWith(roadmap: plan.roadmap.copyWith(phases: [first, next])),
      ]);
      at(DateTime(2027, 1, switchDay - 1, 23, 59));
      expect(today().single.task, walk);
      at(DateTime(2027, 1, switchDay));
      expect(today().single.task, stretch);
    }

    final first = plan.roadmap.phases.single;
    check(first.copyWith(weeks: '1-3'), 22);
    check(first.copyWith(durationWeeks: 1), 8);
    check(first, 15);
    at(DateTime(2027, 2, 10));
    expect(today().single.task, stretch);
  });

  test('prior days do not count toward today', () {
    final done = walk.copyWith(isCompleted: true);
    publishTasks([
      done.copyWith(completedAt: DateTime(2026, 12, 31, 23, 59).toUtc()),
      done.copyWith(completedAt: friday.toUtc()),
      done,
    ]);
    expect(today().map((t) => t.status), [
      CheckIn.pending,
      CheckIn.completed,
      CheckIn.completed,
    ]);
  });

  test('repeated IDs within and across pathways toggle independently', () {
    plans.publish([
      path([walk, walk]),
      path([walk]).copyWith(id: 'second'),
    ]);
    actions.toggle(today().first);
    actions.skip(today()[1]);
    final progress = DailyProgress(today());
    expect(progress.completed, 1);
    expect(progress.skipped, 1);
    expect(progress.percent, 67);
    expect(today().last.status, CheckIn.pending);
    actions.toggle(today().first);
    actions.skip(today()[1]);
    expect(DailyProgress(today()).handled, 0);
  });

  test('refresh keeps edits by identity and prunes removed tasks', () {
    publishTasks([walk, stretch]);
    final preview = walk.copyWith(
      title: 'Short walk',
      customReminderTime: '08:00',
    );
    actions.edit(today().first, preview);
    actions.toggle(today().first);
    actions.skip(today().last);
    publishTasks([stretch, walk]);
    expect(today().last.task, preview);
    expect(today().last.status, CheckIn.completed);
    publishTasks([stretch]);
    expect(today().single.status, CheckIn.skipped);
    expect(DailyProgress(today()).allDone, isTrue);
    publishTasks([walk]);
    expect(today().single.task, walk);
    expect(today().single.status, CheckIn.pending);
  });

  test('rejects a stale dialog result after source data changes', () {
    publishTasks([walk]);
    actions.toggle(today().single);
    final stale = today().single;
    final changed = walk.copyWith(title: 'Brisk walk');
    publishTasks([changed]);
    actions.edit(stale, stretch);
    expect(today().single.task, changed);
    expect(today().single.status, CheckIn.pending);
  });

  test('progress resets only on a new day or account', () {
    final plan = path([walk]);
    plans.publish([plan]);
    actions.toggle(today().single);
    at(DateTime(2027, 1, 1, 18));
    expect(today().single.status, CheckIn.completed);
    at(DateTime(2027, 1, 2));
    expect(today().single.status, CheckIn.pending);
    actions.skip(today().single);
    plans.publish([plan.copyWith(uid: 'lee')]);
    expect(today().single.status, CheckIn.pending);
  });

  test('ignores inactive pathways and plans with no phases', () {
    final plan = path([walk]);
    for (final status in PathwayStatus.values) {
      plans.publish([plan.copyWith(status: status)]);
      expect(today().length, status == PathwayStatus.active ? 1 : 0);
    }
    plans.publish([plan.copyWith(roadmap: plan.roadmap.copyWith(phases: []))]);
    expect(today(), isEmpty);
  });

  test('rounding never announces 100% with a task still pending', () {
    publishTasks([
      ...List.filled(200, walk.copyWith(isCompleted: true)),
      stretch,
    ]);
    expect(DailyProgress(today()).percent, 99);
    actions.skip(today().last);
    expect(DailyProgress(today()).percent, 100);
    expect(DailyProgress(today()).allDone, isTrue);
  });
}
