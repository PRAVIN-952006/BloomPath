import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/dashboard/daily_tasks.dart';
import 'package:bloompath/features/dashboard/dashboard_screen.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'dashboard_fixtures.dart';

class _Profile extends UserProfileNotifier {
  @override
  UserProfile build() =>
      const UserProfile(id: 'demo', displayName: 'Maya Patel', streakDays: 7);
}

List<Override> _overrides(List<PersistedPathway> items) => [
  userProfileProvider.overrideWith(_Profile.new),
  authStateProvider.overrideWith(
    (ref) => Stream.value(const AuthUser(id: 'demo', displayName: 'Sam')),
  ),
  roadmapProvider.overrideWith(() => TestPaths(items)),
];

final _active = [
  testPath('Movement', 'fitness', const [
    Task(taskId: '1', title: 'Walk', durationMinutes: 10),
  ]),
  testPath('Rest', 'sleep', const [
    Task(taskId: '1', title: 'Read', durationMinutes: 15),
  ]),
  testPath('Paused', 'sleep', const [
    Task(taskId: '1', title: 'Hidden'),
  ], status: PathwayStatus.paused),
];

Future<ProviderContainer> _show(
  WidgetTester tester,
  List<PersistedPathway> paths, {
  double width = 390,
  bool dark = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: DashboardScreen()),
      ),
      for (final path in ['/explore', '/pathways'])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text(path)),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(paths),
      child: MaterialApp.router(
        theme: dark ? AppTheme.dark : AppTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(DashboardScreen)),
  );
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      120,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Calendar filters phases and weekdays and resets yesterday’s completion',
    () {
      final monday = DateTime(2026, 12, 28);
      final path = _active.first.copyWith(
        createdAt: monday,
        roadmap: Roadmap(
          id: 'routine',
          title: 'Routine',
          phases: [
            Phase(
              phaseNumber: 1,
              title: 'First',
              weeks: '1-2',
              tasks: [
                Task(
                  taskId: 'mon',
                  title: 'Walk',
                  dayOfWeek: const ['Monday'],
                  isCompleted: true,
                  completedAt: monday,
                ),
              ],
            ),
            const Phase(
              phaseNumber: 2,
              title: 'Second',
              durationWeeks: 1,
              tasks: [Task(taskId: 'daily', title: 'Run')],
            ),
          ],
        ),
      );
      expect(todayFor(path, monday, {}).single.state, TaskState.done);
      expect(todayFor(path, DateTime(2026, 12, 29), {}), isEmpty);
      expect(
        todayFor(path, DateTime(2027, 1, 4), {}).single.state,
        TaskState.pending,
      );
      expect(todayFor(path, DateTime(2027, 1, 11), {}).single.title, 'Run');
    },
  );
  testWidgets('An active path with no tasks shows a rest day', (tester) async {
    await _show(tester, [testPath('Rest', 'sleep', [])]);
    expect(find.text('A day to rest'), findsOneWidget);
    expect(find.text('All done for today'), findsNothing);
  });
  testWidgets('Empty dashboard opens Explore', (tester) async {
    final scope = await _show(tester, []);
    await _tap(tester, find.text('Explore pathways'));
    expect(find.text('/explore'), findsOneWidget);
    expect(scope.read(selectedTabIndexProvider), 1);
  });
  testWidgets('Only active cards appear and open My Pathways', (tester) async {
    final scope = await _show(tester, _active);
    expect(find.textContaining('Maya'), findsOneWidget);
    expect(find.text('Paused'), findsNothing);
    expect(find.text('Hidden'), findsNothing);
    await _tap(tester, find.text('Movement').first);
    expect(find.text('/pathways'), findsOneWidget);
    expect(scope.read(selectedTabIndexProvider), 2);
  });
  testWidgets(
    'Shared task IDs advance independently, skip and resume update the ring',
    (tester) async {
      await _show(tester, _active, width: 360);
      expect(find.text('0%'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('task_card_toggle')).first);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('15 min left'), findsOneWidget);
      await _tap(tester, find.byTooltip('Actions for Read'));
      await _tap(tester, find.text('Skip'));
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('All done for today'), findsOneWidget);
      await _tap(tester, find.byTooltip('Actions for Read'));
      await _tap(tester, find.text('Resume task'));
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('All done for today'), findsNothing);
    },
  );
  testWidgets('Task edits stay local and survive completion', (tester) async {
    await _show(tester, _active);
    await _tap(tester, find.byTooltip('Actions for Walk'));
    await _tap(tester, find.text('Modify task'));
    await tester.enterText(find.byType(TextFormField), 'Walk outside');
    await _tap(tester, find.text('Save'));
    await _tap(tester, find.byTooltip('Actions for Walk outside'));
    await _tap(tester, find.text('Edit reminder'));
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.byKey(const Key('task_card_toggle')).first);
    expect(find.text('Walk outside'), findsOneWidget);
    expect(find.text('Anytime'), findsOneWidget);
    expect(_active.first.roadmap.phases.first.tasks.first.title, 'Walk');
  });
  for (final width in [360.0, 390.0]) {
    for (final dark in [true, false]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('Width $width, dark=$dark, scale=$scale', (tester) async {
          await _show(
            tester,
            [
              testPath(
                'A long pathway name for a small screen',
                'fitness',
                const [
                  Task(
                    taskId: '1',
                    title: 'Stretch your arms and legs before going for a walk',
                    isCompleted: true,
                    recommendedTime: 'After a long morning meeting',
                  ),
                ],
              ),
            ],
            width: width,
            dark: dark,
            scale: scale,
          );
          expect(find.text('100%'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byKey(const Key('task_card_toggle')),
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
