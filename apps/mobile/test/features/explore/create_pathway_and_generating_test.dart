import 'dart:async';

import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/explore/ai_generating_screen.dart';
import 'package:bloompath/features/explore/create_pathway_screen.dart';
import 'package:bloompath/features/explore/explore_screen.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/ai_service.dart';
import 'package:bloompath/services/template_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Roadmap _makeRoadmap({
  required String id,
  required String title,
  required String category,
  String description = 'Curated starter description.',
}) {
  return Roadmap.fromJson(<String, dynamic>{
    'id': id,
    'title': title,
    'category': category,
    'description': description,
    'estimatedDurationWeeks': 2,
    'safetyDisclaimer': 'General wellness guidance only.',
    'phases': <Map<String, dynamic>>[
      <String, dynamic>{
        'phaseNumber': 1,
        'title': 'Phase 1: Starter Anchor',
        'tasks': <Map<String, dynamic>>[
          <String, dynamic>{
            'taskId': '$id-t1',
            'title': 'Daily Core Habit',
            'durationMinutes': 10,
          },
        ],
      },
    ],
  });
}

final List<Roadmap> _sampleTemplates = <Roadmap>[
  _makeRoadmap(
    id: 'sleep-circadian-reset-v1',
    title: '2-Week Circadian Sleep Reset',
    category: 'sleep',
    description: 'Reset your circadian rhythm and fix late-night insomnia.',
  ),
  _makeRoadmap(
    id: 'skincare-acne-safe-routine-v1',
    title: '2-Week Acne-Safe Skincare Reset',
    category: 'skincare',
    description: 'Gentle acne-safe routine for pimples and oily skin.',
  ),
  _makeRoadmap(
    id: 'fitness-beginner-bodyweight-v1',
    title: '2-Week Beginner Bodyweight Strength Plan',
    category: 'fitness',
    description: 'Beginner home bodyweight workout with no equipment.',
  ),
];

class _StubTemplateService implements TemplateService {
  _StubTemplateService(this.templates);

  final List<Roadmap> templates;

  @override
  Future<List<Roadmap>> loadTemplates() async => templates;
}

class _StubUserProfileNotifier extends UserProfileNotifier {
  _StubUserProfileNotifier(this._initial);

  final UserProfile? _initial;

  @override
  UserProfile? build() => _initial;
}

class _ControlledAIService implements AIService {
  _ControlledAIService(this._handler);

  final Future<Roadmap> Function(String goal, String? category, int weeks)
  _handler;

  @override
  Future<Roadmap> generateRoadmap({
    required String goal,
    String? category,
    int durationWeeks = 2,
  }) {
    return _handler(goal, category, durationWeeks);
  }

  @override
  Future<Task> adaptTask({required Task task, required String reason}) async {
    return task;
  }
}

void main() {
  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('Explore CTA -> CreatePathwayScreen', () {
    testWidgets('tapping Create Custom AI Pathway opens CreatePathwayScreen', (
      tester,
    ) async {
      setMobileViewport(tester);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            templateServiceProvider.overrideWithValue(
              _StubTemplateService(_sampleTemplates),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ExploreScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Custom AI Pathway'));
      await tester.pumpAndSettle();

      expect(find.byType(CreatePathwayScreen), findsOneWidget);
      expect(find.byKey(const Key('generate_pathway_button')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('wellness_disclaimer_banner')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('wellness_disclaimer_banner')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'validates 10-300 char bounds, starter chips, and pre-filled preferences',
      (tester) async {
        setMobileViewport(tester);

        const storedProfile = UserProfile(
          id: 'user-1',
          experienceLevel: 'intermediate',
          dailyAvailableMinutes: 30,
          environment: 'gym',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              userProfileProvider.overrideWith(
                () => _StubUserProfileNotifier(storedProfile),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const CreatePathwayScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pre-filled from userProfileProvider.
        final expChip = tester.widget<ChoiceChip>(
          find.byKey(const Key('override_experience_intermediate')),
        );
        final minChip = tester.widget<ChoiceChip>(
          find.byKey(const Key('override_minutes_30')),
        );
        final envChip = tester.widget<ChoiceChip>(
          find.byKey(const Key('override_environment_gym')),
        );
        expect(expChip.selected, isTrue);
        expect(minChip.selected, isTrue);
        expect(envChip.selected, isTrue);

        // Short prompt (<10 chars) is rejected.
        await tester.enterText(
          find.byKey(const Key('custom_goal_prompt_field')),
          '   sleep  ',
        );
        final submitButton = find.byKey(const Key('generate_pathway_button'));
        await tester.ensureVisible(submitButton);
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(find.textContaining('at least 10 characters'), findsOneWidget);
        expect(find.byType(AiGeneratingScreen), findsNothing);

        // Over-limit prompt (>300 chars) is rejected.
        await tester.enterText(
          find.byKey(const Key('custom_goal_prompt_field')),
          'a' * 305,
        );
        await tester.ensureVisible(submitButton);
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(find.textContaining('under 300 characters'), findsOneWidget);
        expect(find.byType(AiGeneratingScreen), findsNothing);

        // Tapping a starter chip fills a valid prompt and updates counter.
        final starterChip = find.widgetWithText(
          ActionChip,
          kStarterGoalPrompts.first,
        );
        await tester.ensureVisible(starterChip);
        await tester.tap(starterChip);
        await tester.pumpAndSettle();

        final counterText = tester.widget<Text>(
          find.byKey(const Key('prompt_char_counter')),
        );
        expect(counterText.data, '${kStarterGoalPrompts.first.length} / 300');
        expect(find.textContaining('under 300 characters'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CreatePathwayScreen renders cleanly at 390x844 in Light and Dark',
      (tester) async {
        setMobileViewport(tester);

        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                templateServiceProvider.overrideWithValue(
                  _StubTemplateService(_sampleTemplates),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: const CreatePathwayScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(CreatePathwayScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('AiGeneratingScreen', () {
    testWidgets(
      'pressing Back mid-load cancels cleanly with zero setState after dispose errors',
      (tester) async {
        setMobileViewport(tester);
        final pending = Completer<Roadmap>();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              aiServiceProvider.overrideWithValue(
                _ControlledAIService((_, _, _) => pending.future),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AiGeneratingScreen(
                              prompt: 'Fix my 3 am insomnia and sleep schedule',
                              minimumLoadingDuration: Duration.zero,
                            ),
                          ),
                        );
                      },
                      child: const Text('Launch'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Launch'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(AiGeneratingScreen), findsOneWidget);
        expect(find.byKey(const Key('ai_loading_phrase')), findsOneWidget);

        // Navigate back mid-load before the AI future completes.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(find.byType(AiGeneratingScreen), findsNothing);

        // Now complete the in-flight future after disposal — must NOT throw.
        pending.complete(_sampleTemplates.first);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'falls back seamlessly to closest curated template on 429 / offline error',
      (tester) async {
        setMobileViewport(tester);

        var attempts = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              aiServiceProvider.overrideWithValue(
                _ControlledAIService((goal, category, weeks) async {
                  attempts++;
                  if (attempts == 1) {
                    throw Exception('HTTP 429 rate limit exceeded');
                  }
                  return const MockAIService().generateRoadmap(
                    goal: goal,
                    category: category,
                    durationWeeks: weeks,
                  );
                }),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AiGeneratingScreen(
                prompt: 'Help me fix my 3 am insomnia and sleep schedule',
                minimumLoadingDuration: Duration.zero,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(find.textContaining('rate-limited'), findsOneWidget);
        expect(find.byType(TemplateDetailSheet), findsOneWidget);
        expect(find.text('2-Week Circadian Sleep Reset'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Retrying AI succeeds on the second attempt.
        await tester.tap(find.byKey(const Key('retry_ai_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(find.text('Your Custom Pathway'), findsOneWidget);
        expect(find.byType(TemplateDetailSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'handles offline SocketException by falling back to closest skincare template',
      (tester) async {
        setMobileViewport(tester);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              aiServiceProvider.overrideWithValue(
                _ControlledAIService((_, _, _) async {
                  throw Exception('SocketException: Device is offline');
                }),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const AiGeneratingScreen(
                prompt: 'I have oily skin and acne pimples every morning',
                minimumLoadingDuration: Duration.zero,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fallback_notice_banner')), findsOneWidget);
        expect(find.textContaining('offline'), findsOneWidget);
        expect(find.text('2-Week Acne-Safe Skincare Reset'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays safety refusal clearly without falling back to curated templates',
      (tester) async {
        setMobileViewport(tester);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              aiServiceProvider.overrideWithValue(
                _ControlledAIService((_, _, _) async {
                  throw const AISafetyRefusalException();
                }),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AiGeneratingScreen(
                prompt: 'Prescribe medication for my severe chest pain',
                minimumLoadingDuration: Duration.zero,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byKey(const Key('safety_refusal_card')), findsOneWidget);
        expect(find.byKey(const Key('revise_goal_button')), findsOneWidget);
        expect(find.byKey(const Key('fallback_notice_banner')), findsNothing);
        expect(find.byType(TemplateDetailSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MockAIService success displays generated roadmap and high-confidence match banner',
      (tester) async {
        setMobileViewport(tester);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              templateServiceProvider.overrideWithValue(
                _StubTemplateService(_sampleTemplates),
              ),
              aiServiceProvider.overrideWithValue(const MockAIService()),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AiGeneratingScreen(
                prompt: 'Fix my 3 am insomnia and circadian sleep schedule',
                minimumLoadingDuration: Duration.zero,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Your Custom Pathway'), findsOneWidget);
        expect(find.byType(TemplateDetailSheet), findsOneWidget);
        expect(find.byKey(const Key('curated_match_banner')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
