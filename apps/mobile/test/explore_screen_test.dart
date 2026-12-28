import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/explore/explore_screen.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/template_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _template({
  required String id,
  required String title,
  required String category,
  String description = 'A test pathway description.',
  int weeks = 2,
  int tasksPerPhase = 3,
}) {
  return <String, dynamic>{
    'id': id,
    'title': title,
    'category': category,
    'description': description,
    'estimatedDurationWeeks': weeks,
    'safetyDisclaimer': 'Test safety disclaimer.',
    'phases': <Map<String, dynamic>>[
      <String, dynamic>{
        'phaseNumber': 1,
        'title': 'Phase 1',
        'tasks': <Map<String, dynamic>>[
          for (var i = 1; i <= tasksPerPhase; i++)
            <String, dynamic>{
              'taskId': '$id-task-$i',
              'title': 'Task $i',
              'durationMinutes': 10,
            },
        ],
      },
    ],
  };
}

final List<Roadmap> _fixtures = <Roadmap>[
  Roadmap.fromJson(
    _template(
      id: 'fitness-beginner',
      title: 'Beginner Bodyweight',
      category: 'fitness',
    ),
  ),
  Roadmap.fromJson(
    _template(
      id: 'fitness-mobility',
      title: 'Morning Mobility',
      category: 'fitness',
    ),
  ),
  Roadmap.fromJson(
    _template(id: 'sleep-reset', title: 'Circadian Reset', category: 'sleep'),
  ),
  Roadmap.fromJson(
    _template(
      id: 'wellness-walk',
      title: 'Daily Walking',
      category: 'wellness',
    ),
  ),
  Roadmap.fromJson(
    _template(
      id: 'hydration-mastery',
      title: 'Hydration Mastery',
      category: 'hydration',
    ),
  ),
];

class _FakeTemplateService implements TemplateService {
  _FakeTemplateService(this.templates);

  final List<Roadmap> templates;

  @override
  Future<List<Roadmap>> loadTemplates() async => templates;
}

void main() {
  Future<void> pumpExplore(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          templateServiceProvider.overrideWithValue(
            _FakeTemplateService(_fixtures),
          ),
        ],
        child: MaterialApp(theme: theme, home: const ExploreScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('ExploreScreen', () {
    testWidgets('renders template cards and category chips', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpExplore(tester, AppTheme.light);

      expect(find.byType(TemplateCard), findsWidgets);
      expect(find.text('All'), findsOneWidget);
      expect(find.byType(FilterChip), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('search filters, shows empty state, and clears', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpExplore(tester, AppTheme.light);
      expect(find.byType(TemplateCard), findsWidgets);

      await tester.enterText(find.byType(TextField), 'qqzz_no_match_xyz');
      await tester.pumpAndSettle();

      expect(find.text('No pathways found'), findsOneWidget);
      expect(find.byType(TemplateCard), findsNothing);

      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pumpAndSettle();

      expect(find.text('No pathways found'), findsNothing);
      expect(find.byType(TemplateCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('category FilterChip filters to Sleep and All restores', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpExplore(tester, AppTheme.light);

      await tester.tap(find.widgetWithText(FilterChip, 'Sleep'));
      await tester.pumpAndSettle();

      expect(find.byType(TemplateCard), findsNWidgets(1));

      await tester.tap(find.widgetWithText(FilterChip, 'All'));
      await tester.pumpAndSettle();

      expect(find.byType(TemplateCard).evaluate().length, greaterThan(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens detail sheet and Adopt shows confirmation SnackBar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpExplore(tester, AppTheme.light);

      await tester.tap(find.byType(TemplateCard).first);
      await tester.pumpAndSettle();

      expect(find.byType(TemplateDetailSheet), findsOneWidget);
      expect(find.text('Phase breakdown'), findsOneWidget);
      expect(find.text('Test safety disclaimer.'), findsOneWidget);
      expect(find.textContaining('test pathway description'), findsWidgets);
      expect(find.text('Adopt This Pathway'), findsOneWidget);

      await tester.tap(find.text('Adopt This Pathway'));
      await tester.pumpAndSettle();

      expect(find.byType(TemplateDetailSheet), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('Adopted "'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Drain the SnackBar display duration and exit animation so no timer
      // remains pending at test teardown.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('renders with zero overflow at 390x844 in Light and Dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpExplore(tester, AppTheme.light);
      expect(find.byType(TemplateCard), findsWidgets);
      expect(tester.takeException(), isNull);

      await pumpExplore(tester, AppTheme.dark);
      expect(find.byType(TemplateCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
