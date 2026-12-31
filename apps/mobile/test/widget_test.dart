import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloompath/main.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';

void main() {
  testWidgets('5-tab shell renders and preserves state across tab switches', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{
      OnboardingCompleteNotifier.storageKey: true,
    });
    final prefs = await SharedPreferences.getInstance();

    final service = MockFirestoreService(prefs: prefs);
    addTearDown(service.dispose);
    await service.saveRoadmap(
      'test-user',
      const Roadmap(
        id: 'start',
        title: 'Daily walks',
        phases: [
          Phase(
            phaseNumber: 1,
            title: 'Begin',
            tasks: [Task(taskId: 'walk', title: 'A short walk')],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          firestoreServiceProvider.overrideWithValue(service),
          authStateProvider.overrideWith(
            (ref) => Stream.value(
              const AuthUser(id: 'test-user', email: 'test@bloompath.dev'),
            ),
          ),
        ],
        child: const BloomPathApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('My Pathways'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    await tester.tap(find.byKey(const Key('task_card_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('1/1 done'), findsOneWidget);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Create Custom AI Pathway'), findsOneWidget);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('1/1 done'), findsOneWidget);

    await tester.tap(find.text('Daily walks').first);
    await tester.pumpAndSettle();
    final bar = find.byType(NavigationBar);
    expect(tester.widget<NavigationBar>(bar).selectedIndex, 2);
    final container = ProviderScope.containerOf(tester.element(bar));
    expect(container.read(selectedTabIndexProvider), 2);
  });
}
