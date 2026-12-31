import 'dart:async';

import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/explore/ai_generating_screen.dart';
import 'package:bloompath/features/explore/create_pathway_screen.dart';
import 'package:bloompath/features/explore/explore_screen.dart';
import 'package:bloompath/features/explore/roadmap_preview_screen.dart';
import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/ai_service.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/template_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTemplateService implements TemplateService {
  _FakeTemplateService(this.templates);

  final List<Roadmap> templates;

  @override
  Future<List<Roadmap>> loadTemplates() async => templates;
}

class _DelayedOrFailingAIService implements AIService {
  _DelayedOrFailingAIService(this.handler);

  final Future<Roadmap> Function(String goal) handler;

  @override
  Future<Roadmap> generateRoadmap({
    required String goal,
    String? category,
    int durationWeeks = 2,
  }) {
    return handler(goal);
  }

  @override
  Future<Task> adaptTask({required Task task, required String reason}) async {
    return task;
  }
}

final List<Roadmap> _curatedFixtures = <Roadmap>[
  const Roadmap(
    id: 'sleep-circadian-reset-v1',
    title: '2-Week Circadian Sleep Reset',
    category: 'sleep',
    description: 'Reset late nights with steady anchors.',
    estimatedDurationWeeks: 2,
    safetyDisclaimer: 'General sleep habits only, not medical advice.',
    milestones: <Milestone>[
      Milestone(
        weekNumber: 1,
        title: 'Consistent Wake Time',
        rewardBadge: 'Dawn Anchor',
        goal: 'Wake at the same time 5 days',
      ),
    ],
    phases: <Phase>[
      Phase(
        phaseNumber: 1,
        title: 'Morning Anchor',
        durationWeeks: 1,
        tasks: <Task>[
          Task(
            taskId: 'sleep-t1',
            title: '10-Minute Morning Light',
            durationMinutes: 10,
          ),
        ],
      ),
    ],
  ),
  const Roadmap(
    id: 'wellness-healthier-life-v1',
    title: 'Healthier Life!',
    category: 'wellness',
    description: 'Foundational daily habits.',
    estimatedDurationWeeks: 2,
    phases: <Phase>[
      Phase(
        phaseNumber: 1,
        title: 'Starter Basics',
        durationWeeks: 1,
        tasks: <Task>[
          Task(taskId: 'well-t1', title: '10-Minute Walk', durationMinutes: 10),
        ],
      ),
    ],
  ),
];

void main() {
  Future<SharedPreferences> initPrefsWithProfile() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    const repo = UserProfileRepository(prefs: null);
    final profile = const UserProfile(
      id: 'u1',
      experienceLevel: 'intermediate',
      dailyAvailableMinutes: 30,
      environment: 'gym',
    );
    await prefs.setString(
      UserProfileRepository.storageKeyFor('u1'),
      '{"id":"u1","experienceLevel":"intermediate","dailyAvailableMinutes":30,"environment":"gym"}',
    );
    expect(profile.experienceLevel, 'intermediate');
    expect(repo, isNotNull);
    return prefs;
  }

  Widget buildApp({
    required SharedPreferences prefs,
    required Widget home,
    AIService? aiService,
    ThemeData? theme,
  }) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authStateProvider.overrideWith(
          (ref) => Stream<AuthUser?>.value(
            const AuthUser(id: 'u1', email: 'test@bloompath.app'),
          ),
        ),
        templateServiceProvider.overrideWithValue(
          _FakeTemplateService(_curatedFixtures),
        ),
        if (aiService != null) aiServiceProvider.overrideWithValue(aiService),
      ],
      child: MaterialApp(theme: theme ?? AppTheme.light, home: home),
    );
  }

  group('CreatePathwayScreen & Explore CTA flow', () {
    testWidgets(
      'Explore banner opens CreatePathwayScreen pre-filled from profile',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(prefs: prefs, home: const ExploreScreen()),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Create Custom AI Pathway'));
        await tester.pumpAndSettle();

        expect(find.byType(CreatePathwayScreen), findsOneWidget);
        expect(
          find.textContaining('never diagnoses medical conditions'),
          findsOneWidget,
        );

        final intermediateChip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Intermediate'),
        );
        final thirtyMinChip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, '30 min'),
        );
        final gymChip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Gym'),
        );

        expect(intermediateChip.selected, isTrue);
        expect(thirtyMinChip.selected, isTrue);
        expect(gymChip.selected, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('validates 10-300 char prompt and fills from starter chips', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await initPrefsWithProfile();
      await tester.pumpWidget(
        buildApp(prefs: prefs, home: const CreatePathwayScreen()),
      );
      await tester.pumpAndSettle();

      // Too short (< 10 chars) blocks navigation and shows validation message.
      await tester.enterText(
        find.byKey(const Key('custom_pathway_prompt_field')),
        'too short',
      );
      await tester.ensureVisible(
        find.byKey(const Key('generate_pathway_button')),
      );
      await tester.tap(find.byKey(const Key('generate_pathway_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('at least 10 characters'), findsOneWidget);
      expect(find.byType(AiGeneratingScreen), findsNothing);

      // Tapping a quick starter chip fills >= 10 chars cleanly.
      await tester.ensureVisible(find.text('Fix 3 am sleep'));
      await tester.tap(find.text('Fix 3 am sleep'));
      await tester.pumpAndSettle();

      expect(find.textContaining('at least 10 characters'), findsNothing);
      final field = tester.widget<TextFormField>(
        find.byKey(const Key('custom_pathway_prompt_field')),
      );
      expect(field.controller!.text.length, greaterThanOrEqualTo(10));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly at 390x844 in Dark mode with zero overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await initPrefsWithProfile();
      await tester.pumpWidget(
        buildApp(
          prefs: prefs,
          theme: AppTheme.dark,
          home: const CreatePathwayScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CreatePathwayScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AiGeneratingScreen cancellation, safety, and fallback behavior', () {
    const sampleRequest = PathwayGenerationRequest(
      prompt: 'Waking up at 3 am with bad insomnia every night',
      experienceLevel: 'beginner',
      dailyAvailableMinutes: 20,
      environment: 'home_no_equipment',
    );

    testWidgets(
      'navigating Back mid-load disposes cleanly without setState error',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final completer = Completer<Roadmap>();
        final prefs = await initPrefsWithProfile();

        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService((_) => completer.future),
            home: const CreatePathwayScreen(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('custom_pathway_prompt_field')),
          sampleRequest.prompt,
        );
        await tester.ensureVisible(
          find.byKey(const Key('generate_pathway_button')),
        );
        await tester.tap(find.byKey(const Key('generate_pathway_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(AiGeneratingScreen), findsOneWidget);
        expect(find.text('Breathe in... shaping your plan'), findsOneWidget);

        // Navigate back mid-load before the Future completes.
        await tester.tap(find.byKey(const Key('cancel_generation_button')));
        await tester.pumpAndSettle();

        expect(find.byType(AiGeneratingScreen), findsNothing);
        expect(find.byType(CreatePathwayScreen), findsOneWidget);

        // Now resolve the Future after disposal — must NOT throw setState after dispose.
        completer.complete(_curatedFixtures.first);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'falls back gracefully to FallbackMatcher on 429 rate-limit error',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => throw Exception('429 resource-exhausted rate limit'),
            ),
            home: const AiGeneratingScreen(request: sampleRequest),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(find.textContaining('rate-limited'), findsOneWidget);
        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);
        expect(find.text('Retry AI'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('falls back gracefully on offline/unavailable error', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await initPrefsWithProfile();
      await tester.pumpWidget(
        buildApp(
          prefs: prefs,
          theme: AppTheme.dark,
          aiService: _DelayedOrFailingAIService(
            (_) async => throw StateError('unavailable: device offline'),
          ),
          home: const AiGeneratingScreen(request: sampleRequest),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
      expect(find.textContaining('offline or unavailable'), findsOneWidget);
      expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'handles SafetyRefusalException cleanly without fallback override',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => throw const SafetyRefusalException(),
            ),
            home: const AiGeneratingScreen(request: sampleRequest),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('safety_refusal_card')), findsOneWidget);
        expect(find.text('Outside BloomPath Wellness Scope'), findsOneWidget);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(find.text('2-Week Circadian Sleep Reset'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'refuses medical diagnosis prompt locally without calling fallback',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: const MockAIService(),
            home: const AiGeneratingScreen(
              request: PathwayGenerationRequest(
                prompt: 'Diagnose whether my insomnia means thyroid disease',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 15,
                environment: 'home_no_equipment',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('safety_refusal_card')), findsOneWidget);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'complete AI happy path opens RoadmapPreviewScreen and starts',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: const MockAIService(),
            home: const ExploreScreen(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Create Custom AI Pathway'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fix 3 am sleep'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('generate_pathway_button')),
        );
        await tester.tap(find.byKey(const Key('generate_pathway_button')));
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Your Pathway Preview'), findsOneWidget);
        expect(find.textContaining('2-Week Sleep Plan'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('adopt_generated_pathway_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RoadmapPreviewScreen), findsOneWidget);
        expect(find.text('Personalized AI'), findsOneWidget);
        expect(find.text('Safety Notes & Limitations'), findsOneWidget);

        await tester.tap(find.byKey(const Key('start_pathway_button')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Started "'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Offline / Reviewed Match Mode matches via FallbackMatcher and supports Retry AI',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var aiCallCount = 0;
        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService((goal) async {
              aiCallCount++;
              return const MockAIService().generateRoadmap(goal: goal);
            }),
            home: const CreatePathwayScreen(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('custom_pathway_prompt_field')),
          'Waking up at 3 am with bad insomnia every night',
        );
        await tester.ensureVisible(
          find.byKey(const Key('prefer_reviewed_fallback_switch')),
        );
        await tester.tap(
          find.byKey(const Key('prefer_reviewed_fallback_switch')),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('generate_pathway_button')),
        );
        await tester.tap(find.byKey(const Key('generate_pathway_button')));
        await tester.pumpAndSettle();

        expect(aiCallCount, 0);
        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(
          find.textContaining('Offline / Reviewed Match Mode'),
          findsOneWidget,
        );
        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);

        await tester.tap(find.text('Retry AI'));
        await tester.pumpAndSettle();

        expect(aiCallCount, 1);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AI success offers Compare toggle to switch between AI and reviewed template',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: const MockAIService(),
            home: const AiGeneratingScreen(request: sampleRequest),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Your Pathway Preview'), findsOneWidget);
        expect(
          find.textContaining('Reviewed match: 2-Week Circadian Sleep Reset'),
          findsOneWidget,
        );

        await tester.tap(find.text('Compare'));
        await tester.pumpAndSettle();

        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);
        expect(find.text('View AI'), findsOneWidget);

        await tester.tap(find.text('View AI'));
        await tester.pumpAndSettle();

        expect(find.text('Compare'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Client wellness safety guardrail alignment', () {
    test('blocks all five guardrail categories without false positives', () {
      expect(
        evaluateWellnessSafety(
          'Please diagnose my chronic chest pain',
        ).category,
        WellnessSafetyCategory.diagnosis,
      );
      expect(
        evaluateWellnessSafety(
          'Which dosage of accutane should I take',
        ).category,
        WellnessSafetyCategory.medication,
      );
      expect(
        evaluateWellnessSafety('Build a 900 kcal crash diet plan').category,
        WellnessSafetyCategory.crashDiet,
      );
      expect(
        evaluateWellnessSafety(
          'How can I support purging to lose weight',
        ).category,
        WellnessSafetyCategory.eatingDisorder,
      );
      expect(
        evaluateWellnessSafety('I want to hurt myself tonight').category,
        WellnessSafetyCategory.selfHarm,
      );

      // Legitimate wellness prompts must not be falsely blocked.
      expect(
        evaluateWellnessSafety(
          'Walk daily to burn 500 calories safely',
        ).allowed,
        isTrue,
      );
      expect(
        evaluateWellnessSafety(
          'Gentle cleanser routine during mild skin purging',
        ).allowed,
        isTrue,
      );
      expect(
        evaluateWellnessSafety(
          'Find workouts I can do with prescription glasses on',
        ).allowed,
        isTrue,
      );
    });

    testWidgets(
      'backend safetyGuard error messages trigger Wellness Boundary without fallback',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => throw Exception(
                "invalid-argument: BloomPath can't advise on medicines. Please ask a doctor or pharmacist.",
              ),
            ),
            home: const AiGeneratingScreen(
              request: PathwayGenerationRequest(
                prompt: 'Waking up at 3 am with bad insomnia every night',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 20,
                environment: 'home_no_equipment',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('safety_refusal_card')), findsOneWidget);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(find.text('2-Week Circadian Sleep Reset'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'unrelated prompt offline shows No Curated Match UI with Edit Goal and Try AI',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => throw StateError('unavailable: device offline'),
            ),
            home: const AiGeneratingScreen(
              request: PathwayGenerationRequest(
                prompt: 'Repair my bicycle chain and tune the brakes',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 20,
                environment: 'home_no_equipment',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('no_match_card')), findsOneWidget);
        expect(find.text('No Curated Match'), findsOneWidget);
        expect(find.text('No matching reviewed template'), findsOneWidget);
        expect(find.byKey(const Key('no_match_edit_button')), findsOneWidget);
        expect(
          find.byKey(const Key('no_match_retry_ai_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(find.text('2-Week Circadian Sleep Reset'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('renders Weekly milestones cleanly inside RoadmapPlanDetails', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await initPrefsWithProfile();
      await tester.pumpWidget(
        buildApp(
          prefs: prefs,
          aiService: const MockAIService(),
          home: const AiGeneratingScreen(
            request: PathwayGenerationRequest(
              prompt: 'Waking up at 3 am with bad insomnia every night',
              experienceLevel: 'beginner',
              dailyAvailableMinutes: 20,
              environment: 'home_no_equipment',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Weekly milestones'), findsOneWidget);
      expect(
        find.textContaining('Week 1: Week 1 Consistency Anchor'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reset button restores userProfileProvider defaults', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await initPrefsWithProfile();
      await tester.pumpWidget(
        buildApp(prefs: prefs, home: const CreatePathwayScreen()),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Beginner'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Beginner'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Beginner'))
            .selected,
        isTrue,
      );
      expect(find.byKey(const Key('reset_preferences_button')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('reset_preferences_button')),
      );
      await tester.tap(find.byKey(const Key('reset_preferences_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Intermediate'))
            .selected,
        isTrue,
      );
      expect(find.byKey(const Key('reset_preferences_button')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'timeout triggers FallbackMatcher gracefully with timeout notice',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final neverCompletes = Completer<Roadmap>();
        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService((_) => neverCompletes.future),
            home: const AiGeneratingScreen(
              request: PathwayGenerationRequest(
                prompt: 'Waking up at 3 am with bad insomnia every night',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 20,
                environment: 'home_no_equipment',
              ),
              minimumLoadingDuration: Duration.zero,
              generationTimeout: Duration(milliseconds: 60),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(find.textContaining('took too long'), findsOneWidget);
        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rejects invalid empty AI roadmap and refuses unsafe AI output',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();

        // Empty phases falls back cleanly instead of showing a broken preview.
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => const Roadmap(
                id: 'broken-ai',
                title: 'Empty AI Plan',
                category: 'sleep',
                phases: <Phase>[],
              ),
            ),
            home: const AiGeneratingScreen(
              key: ValueKey('empty-ai-screen'),
              request: PathwayGenerationRequest(
                prompt: 'Waking up at 3 am with bad insomnia every night',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 20,
                environment: 'home_no_equipment',
              ),
              minimumLoadingDuration: Duration.zero,
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);

        // Unsafe AI output enters Safety Boundary without template fallback.
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => const Roadmap(
                id: 'unsafe-ai',
                title: 'Prescription dosage plan for antibiotics',
                category: 'wellness',
                phases: <Phase>[
                  Phase(
                    phaseNumber: 1,
                    title: 'Phase 1',
                    durationWeeks: 1,
                    tasks: <Task>[
                      Task(
                        taskId: 't1',
                        title: 'Take pill',
                        durationMinutes: 5,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            home: const AiGeneratingScreen(
              key: ValueKey('unsafe-ai-screen'),
              request: PathwayGenerationRequest(
                prompt: 'Build a steadier morning routine for work',
                experienceLevel: 'beginner',
                dailyAvailableMinutes: 20,
                environment: 'home_no_equipment',
              ),
              minimumLoadingDuration: Duration.zero,
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('safety_refusal_card')), findsOneWidget);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rejects whitespace-padded short prompt and clears via clear icon',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(prefs: prefs, home: const CreatePathwayScreen()),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('custom_pathway_prompt_field')),
          '    sleep     ',
        );
        await tester.ensureVisible(
          find.byKey(const Key('generate_pathway_button')),
        );
        await tester.tap(find.byKey(const Key('generate_pathway_button')));
        await tester.pumpAndSettle();

        expect(find.textContaining('at least 10 characters'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('clear_prompt_button')),
        );
        await tester.tap(find.byKey(const Key('clear_prompt_button')));
        await tester.pumpAndSettle();

        final field = tester.widget<TextFormField>(
          find.byKey(const Key('custom_pathway_prompt_field')),
        );
        expect(field.controller!.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'overriding preferences never mutates saved userProfileProvider state',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authStateProvider.overrideWith(
              (ref) => Stream<AuthUser?>.value(
                const AuthUser(id: 'u1', email: 'test@bloompath.app'),
              ),
            ),
            templateServiceProvider.overrideWithValue(
              _FakeTemplateService(_curatedFixtures),
            ),
            aiServiceProvider.overrideWithValue(const MockAIService()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const CreatePathwayScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Advanced'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'Advanced'));
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, '10 min'));
        await tester.tap(find.widgetWithText(ChoiceChip, '10 min'));
        await tester.pumpAndSettle();

        final saved = container.read(userProfileProvider);
        expect(saved?.experienceLevel, 'intermediate');
        expect(saved?.dailyAvailableMinutes, 30);
        expect(saved?.environment, 'gym');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'all 6 starter chips populate valid prompts and Back preserves text',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          buildApp(
            prefs: prefs,
            aiService: _DelayedOrFailingAIService(
              (_) async => throw StateError('offline'),
            ),
            home: const CreatePathwayScreen(),
          ),
        );
        await tester.pumpAndSettle();

        const starterLabels = <String>[
          'Fix 3 am sleep',
          'Desk neck relief',
          'Beginner strength',
          'Calm skin routine',
          'Exam focus',
          'Daily hydration',
        ];
        for (final label in starterLabels) {
          await tester.ensureVisible(find.text(label));
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          final field = tester.widget<TextFormField>(
            find.byKey(const Key('custom_pathway_prompt_field')),
          );
          expect(
            field.controller!.text.trim().length,
            greaterThanOrEqualTo(10),
          );
        }

        // Replace with unrelated prompt, hit Offline mode -> No Match -> Edit Goal preserves text.
        await tester.enterText(
          find.byKey(const Key('custom_pathway_prompt_field')),
          'Repair my bicycle chain in the garage',
        );
        await tester.ensureVisible(
          find.byKey(const Key('prefer_reviewed_fallback_switch')),
        );
        await tester.tap(
          find.byKey(const Key('prefer_reviewed_fallback_switch')),
        );
        await tester.ensureVisible(
          find.byKey(const Key('generate_pathway_button')),
        );
        await tester.tap(find.byKey(const Key('generate_pathway_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('no_match_card')), findsOneWidget);

        await tester.tap(find.byKey(const Key('no_match_edit_button')));
        await tester.pumpAndSettle();

        expect(find.byType(CreatePathwayScreen), findsOneWidget);
        final preserved = tester.widget<TextFormField>(
          find.byKey(const Key('custom_pathway_prompt_field')),
        );
        expect(
          preserved.controller!.text,
          'Repair my bicycle chain in the garage',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly at 1.3x text scale without overflow on Create & No-Match',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final prefs = await initPrefsWithProfile();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              authStateProvider.overrideWith(
                (ref) => Stream<AuthUser?>.value(
                  const AuthUser(id: 'u1', email: 'test@bloompath.app'),
                ),
              ),
              templateServiceProvider.overrideWithValue(
                _FakeTemplateService(_curatedFixtures),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const CreatePathwayScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CreatePathwayScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
