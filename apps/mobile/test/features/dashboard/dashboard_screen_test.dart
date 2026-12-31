import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloompath/core/app_router.dart';
import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/dashboard/dashboard_provider.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';

class _Onboarded extends OnboardingCompleteNotifier {
  @override
  bool build() => true;
}

class _Profile extends UserProfileNotifier {
  _Profile(this.name);
  final String name;

  @override
  UserProfile build() =>
      UserProfile(id: 'user', displayName: name, streakDays: 7);
}

class _Plans extends RoadmapNotifier {
  _Plans(this.initial);
  final RoadmapState initial;
  int refreshes = 0;

  @override
  RoadmapState build() => initial;

  @override
  Future<void> refresh() async {
    refreshes++;
    state = state.copyWith(clearError: true, isLoading: false);
  }
}

const walk = Task(
  taskId: 'w',
  title: 'Walk',
  durationMinutes: 5,
  recommendedTime: '07:30',
);
const breathe = Task(taskId: 'b', title: 'Breathe');

PersistedPathway plan({
  String title = 'Morning',
  List<Task> tasks = const [walk, breathe],
}) {
  final start = DateTime(2027, 1, 1);
  return PersistedPathway(
    id: title,
    uid: 'user',
    createdAt: start,
    updatedAt: start,
    source: 'template',
    status: PathwayStatus.active,
    roadmap: Roadmap(
      id: title,
      title: title,
      phases: [Phase(phaseNumber: 1, title: 'Begin', tasks: tasks)],
    ),
  );
}

Future<ProviderContainer> showHome(
  WidgetTester tester, {
  RoadmapState? state,
  String name = 'Mira',
  AuthUser user = const AuthUser(id: 'user', displayName: 'Alex'),
  int hour = 9,
  Size size = const Size(390, 844),
  bool dark = false,
  double scale = 1,
  bool reduceMotion = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      onboardingCompleteProvider.overrideWith(_Onboarded.new),
      authStateProvider.overrideWith((ref) => Stream.value(user)),
      userProfileProvider.overrideWith(() => _Profile(name)),
      dashboardTimeProvider.overrideWithValue(DateTime(2027, 1, 1, hour)),
      roadmapProvider.overrideWith(
        () => _Plans(state ?? RoadmapState(pathways: [plan()])),
      ),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(appRouterProvider);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: dark ? AppTheme.dark : AppTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
      ),
    ),
  );
  if (state?.isLoading == true) {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  } else {
    await tester.pumpAndSettle();
  }
  return container;
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final toggles = find.byKey(const Key('task_card_toggle'));
  final menus = find.byIcon(Icons.more_horiz_rounded);
  Future<void> openFirstMenu(WidgetTester tester) async {
    await tester.dragUntilVisible(
      find.text('Today’s checklist'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tap(tester, menus.first);
  }

  testWidgets('empty CTA opens the real Explore branch and selects its tab', (
    tester,
  ) async {
    final container = await showHome(tester, state: const RoadmapState());
    await tap(tester, find.text('Explore pathways'));
    expect(find.text('Create Custom AI Pathway'), findsOneWidget);
    expect(container.read(selectedTabIndexProvider), 1);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets(
    'complete, skip and undo update both progress indicators and speech',
    (tester) async {
      await showHome(tester, reduceMotion: true);
      expect(find.text('Good morning, Mira'), findsOneWidget);
      expect(find.text('7 Day Streak'), findsOneWidget);
      expect(find.text('0/2 done'), findsOneWidget);
      await tester.tap(toggles.first);
      await tester.pump();
      expect(find.text('1/2 done'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        .5,
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .5,
      );
      await tap(tester, find.byTooltip('Actions for Breathe'));
      await tap(tester, find.text('Skip'));
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('All done for today'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp('2 of 2 done, 100%, 1 completed · 1 skipped'),
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Undo'));
      expect(find.text('1/2 done'), findsOneWidget);
      await tap(tester, toggles.first);
      await tap(tester, menus.last);
      await tap(tester, find.text('Skip'));
      await tap(tester, menus.last);
      await tap(tester, find.text('Undo skip'));
      expect(find.text('All done for today'), findsNothing);
      expect(find.text('0%'), findsOneWidget);
    },
  );

  testWidgets(
    'a skip only advances its own pathway, even with a shared task ID',
    (tester) async {
      await showHome(
        tester,
        state: RoadmapState(
          pathways: [
            plan(tasks: [walk]),
            plan(title: 'Evening', tasks: [walk]).copyWith(source: 'ai'),
          ],
        ),
      );
      await openFirstMenu(tester);
      await tap(tester, find.text('Skip'));
      expect(find.text('1/2 done'), findsOneWidget);
      expect(find.text('0 completed · 1 skipped'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Morning, Wellness, Curated, 1/1 done')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Evening, Wellness, AI, 0/1 done')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'an initial failure offers retry before showing the empty state',
    (tester) async {
      await showHome(
        tester,
        state: const RoadmapState(errorMessage: 'Offline'),
      );
      expect(find.text('Explore pathways'), findsNothing);
      await tap(tester, find.text('Retry'));
      expect(find.text('Explore pathways'), findsOneWidget);
    },
  );

  testWidgets(
    'active rest day is distinct from an empty account and completion',
    (tester) async {
      await showHome(
        tester,
        state: RoadmapState(
          pathways: [
            plan(
              tasks: [
                walk.copyWith(dayOfWeek: ['Sat']),
              ],
            ),
          ],
        ),
      );
      expect(find.text('0/0 done'), findsOneWidget);
      expect(find.text('No tasks scheduled today'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Explore pathways'), findsNothing);
      expect(find.text('All done for today'), findsNothing);
    },
  );

  testWidgets('loading shows a labeled indicator', (tester) async {
    await showHome(tester, state: const RoadmapState(isLoading: true));
    expect(find.bySemanticsLabel('Loading pathways'), findsOneWidget);
    expect(find.text('Explore pathways'), findsNothing);
  });

  testWidgets('retry and pull to refresh keep the cached checklist', (
    tester,
  ) async {
    final container = await showHome(
      tester,
      state: RoadmapState(errorMessage: 'Offline', pathways: [plan()]),
    );
    final plans = container.read(roadmapProvider.notifier) as _Plans;
    expect(find.text('0/2 done'), findsOneWidget);
    await tap(tester, find.text('Retry'));
    expect(plans.refreshes, 1);
    expect(find.text('Offline'), findsNothing);
    await tap(tester, toggles.first);
    await tester.fling(find.byType(ListView), const Offset(0, 320), 900);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(120, 180), const Offset(0, 450));
    await tester.pumpAndSettle();
    expect(plans.refreshes, 2);
    expect(find.text('1/2 done'), findsOneWidget);
  });

  testWidgets(
    'modify validates and previews name and duration without changing roadmap',
    (tester) async {
      final container = await showHome(
        tester,
        size: const Size(360, 800),
        scale: 1.3,
      );
      await openFirstMenu(tester);
      await tap(tester, find.text('Modify Task'));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, '  ');
      await tester.enterText(fields.last, '-1');
      await tap(tester, find.text('Apply for today'));
      expect(find.text('Enter a task name'), findsOneWidget);
      expect(find.text('Enter 0–1440'), findsOneWidget);
      await tester.enterText(fields.first, 'Slow walk ');
      await tester.enterText(fields.last, '8');
      await tap(tester, find.text('Apply for today'));
      expect(find.text('Slow walk'), findsOneWidget);
      expect(find.text('8 min'), findsOneWidget);
      expect(container.read(roadmapProvider).activeTasks.first, walk);
    },
  );

  testWidgets(
    'reminder starts at the task time and can be previewed or cancelled',
    (tester) async {
      await showHome(
        tester,
        size: const Size(360, 800),
        dark: true,
        scale: 1.3,
      );
      await openFirstMenu(tester);
      await tap(tester, find.text('Edit Reminder'));
      expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime,
        const TimeOfDay(hour: 7, minute: 30),
      );
      await tap(tester, find.text('PM'));
      await tap(tester, find.text('Preview'));
      expect(find.textContaining('No notification scheduled.'), findsOneWidget);
      expect(find.textContaining('7:30 PM'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await openFirstMenu(tester);
      await tap(tester, find.text('Edit Reminder'));
      await tap(tester, find.text('Cancel'));
      expect(find.textContaining('7:30 PM'), findsOneWidget);
    },
  );

  for (final (hour, user, greeting) in [
    (
      12,
      const AuthUser(id: 'user', displayName: ' Alex '),
      'Good afternoon, Alex',
    ),
    (
      18,
      const AuthUser(id: 'user', email: 'kai@example.com'),
      'Good evening, kai',
    ),
    (7, const AuthUser(id: 'user'), 'Good morning'),
  ]) {
    testWidgets('fallback greeting at $hour', (tester) async {
      await showHome(tester, hour: hour, user: user, name: ' null ');
      expect(find.text(greeting), findsOneWidget);
    });
  }

  for (final size in [const Size(360, 800), const Size(390, 844)]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('long content $size dark=$dark scale=$scale', (
          tester,
        ) async {
          final long =
              'A very long name without truncating the actual underlying value ' *
              3;
          final task = walk.copyWith(
            title: long,
            recommendedTime: 'before_the_first_screen_session_of_the_morning',
          );
          await showHome(
            tester,
            size: size,
            dark: dark,
            scale: scale,
            name: long,
            state: RoadmapState(
              pathways: [
                plan(title: long, tasks: [task]),
                plan(
                  title: 'Second',
                  tasks: [task.copyWith(isCompleted: true)],
                ),
                plan(title: 'Third', tasks: []),
              ],
            ),
          );
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(-440, 0),
          );
          await tester.pumpAndSettle();
          expect(find.text('Third').hitTestable(), findsOneWidget);
          await openFirstMenu(tester);
          await tap(tester, find.text('Skip'));
          expect(find.text('Skipped'), findsOneWidget);
          await tap(tester, toggles.first);
          await tap(tester, toggles.first);
          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(find.text('Completed'), findsWidgets);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
