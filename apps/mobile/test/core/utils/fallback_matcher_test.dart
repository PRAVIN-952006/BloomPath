import 'package:bloompath/core/utils/fallback_matcher.dart';
import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

Roadmap _template({
  required String id,
  required String title,
  required String category,
  String description = '',
  String targetAudience = 'All adults building healthy daily habits',
  int avgTaskMinutes = 10,
}) {
  return Roadmap(
    id: id,
    title: title,
    category: category,
    description: description,
    targetAudience: targetAudience,
    estimatedDurationWeeks: 2,
    milestones: const <Milestone>[
      Milestone(
        weekNumber: 1,
        title: 'Week 1',
        rewardBadge: 'Starter',
        goal: 'Build consistency',
      ),
    ],
    phases: <Phase>[
      Phase(
        phaseNumber: 1,
        title: 'Phase 1',
        durationWeeks: 1,
        tasks: <Task>[
          Task(
            taskId: '$id-t1',
            title: 'Core daily step',
            durationMinutes: avgTaskMinutes,
          ),
        ],
      ),
    ],
  );
}

final List<Roadmap> _templates = <Roadmap>[
  _template(
    id: 'sleep-circadian-reset-v1',
    title: '2-Week Circadian Sleep Reset',
    category: 'sleep',
    description: 'Consistent bedtime and morning sunlight routine.',
  ),
  _template(
    id: 'skincare-acne-safe-routine-v1',
    title: '2-Week Acne-Safe Skincare Reset',
    category: 'skincare',
    description: 'Gentle cleanser, moisturizer, and SPF habit.',
  ),
  _template(
    id: 'fitness-beginner-bodyweight-v1',
    title: '2-Week Beginner Bodyweight Strength Plan',
    category: 'fitness',
    description: 'Low-impact home or gym strength workouts.',
    targetAudience: 'Beginners building strength habits',
    avgTaskMinutes: 15,
  ),
  _template(
    id: 'fitness-couch-to-5k-v1',
    title: '8-Week Couch to 5K',
    category: 'fitness',
    description: 'Gradual running stamina program.',
    targetAudience: 'Intermediate runners preparing for 5K',
    avgTaskMinutes: 35,
  ),
  _template(
    id: 'study-focus-v1',
    title: 'Study Focus Plan',
    category: 'study',
    description: 'Structured distraction-free study sessions for exams.',
  ),
  _template(
    id: 'ergonomics-desk-posture-reset-v1',
    title: '2-Week Desk Ergonomics & Posture Reset',
    category: 'ergonomics',
    description: 'Neck, shoulder, and lower-back mobility breaks at your desk.',
  ),
  _template(
    id: 'eyecare-screen-break-reset-v1',
    title: '2-Week Screen & Eye Strain Reset',
    category: 'eyecare',
    description: '20-20-20 eye breaks for heavy laptop use.',
  ),
  _template(
    id: 'hydration-daily-mastery-v1',
    title: '2-Week Daily Hydration Mastery',
    category: 'hydration',
    description: 'Steady water intake reminders across the day.',
  ),
  _template(
    id: 'mental-mindful-breathing-reset-v1',
    title: '2-Week Mindful Breathing & Focus Reset',
    category: 'mental',
    description: 'Short breathing resets for stress and anxiety relief.',
  ),
  _template(
    id: 'nutrition-everyday-meals-v1',
    title: '2-Week Everyday Balanced Meals',
    category: 'nutrition',
    description: 'Simple balanced home meal planning.',
  ),
  _template(
    id: 'nutrition-hostel-meals-v1',
    title: '2-Week Hostel Nutrition Reset',
    category: 'nutrition',
    description: 'Practical protein and veggies choices for hostel dining.',
  ),
  _template(
    id: 'haircare-scalp-routine-v1',
    title: '2-Week Scalp & Hair Care Basics',
    category: 'haircare',
    description: 'Gentle wash and scalp care routine.',
  ),
  _template(
    id: 'wellness-healthier-life-v1',
    title: 'Healthier Life!',
    category: 'wellness',
    description: 'Balanced foundational daily wellness habits.',
  ),
];

void main() {
  const matcher = FallbackMatcher();

  group('FallbackMatcher.tokenize', () {
    test('normalizes case, punctuation, stop words, and phrase bigrams', () {
      final tokens = matcher.tokenize(
        'I keep waking up at 3 AM with severe Neck Pain!!',
      );
      expect(tokens, contains('3 am'));
      expect(tokens, contains('neck pain'));
      expect(tokens, contains('neck'));
      expect(tokens, isNot(contains('i')));
      expect(tokens, isNot(contains('with')));
    });

    test('returns empty list for blank or punctuation-only prompts', () {
      expect(matcher.tokenize('   '), isEmpty);
      expect(matcher.tokenize('... --- !!!'), isEmpty);
    });
  });

  group('FallbackMatcher.match synonyms and categories', () {
    test('maps insomnia / 3 am prompts to sleep with high confidence', () {
      final result = matcher.match(
        'Waking up at 3 am with bad insomnia',
        _templates,
      );
      expect(result.template?.id, 'sleep-circadian-reset-v1');
      expect(result.matchedCategories, contains('sleep'));
      expect(result.matchedTokens, containsAll(<String>['3 am', 'insomnia']));
      expect(result.isHighConfidence, isTrue);
    });

    test('maps pimples and acne prompts to skincare', () {
      final result = matcher.match(
        'Dealing with pimples and acne breakouts on forehead',
        _templates,
      );
      expect(result.template?.id, 'skincare-acne-safe-routine-v1');
      expect(result.matchedCategories.first, 'skincare');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps gym workout prompts to fitness', () {
      final result = matcher.match(
        'Want a consistent gym workout to build strength',
        _templates,
        experienceLevel: 'beginner',
        dailyAvailableMinutes: 15,
      );
      expect(result.template?.category, 'fitness');
      expect(result.template?.id, 'fitness-beginner-bodyweight-v1');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps exam focus prompts to study', () {
      final result = matcher.match(
        'Cannot focus while studying for my upcoming exam',
        _templates,
      );
      expect(result.template?.id, 'study-focus-v1');
      expect(result.matchedCategories.first, 'study');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps desk and neck stiffness prompts to ergonomics', () {
      final result = matcher.match(
        'My neck and shoulders feel stiff sitting at my desk',
        _templates,
      );
      expect(result.template?.id, 'ergonomics-desk-posture-reset-v1');
      expect(result.matchedCategories.first, 'ergonomics');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps screen and eye strain prompts to eyecare', () {
      final result = matcher.match(
        'Eyes feel blurry from staring at my laptop screen too long',
        _templates,
      );
      expect(result.template?.id, 'eyecare-screen-break-reset-v1');
      expect(result.matchedCategories.first, 'eyecare');
    });

    test('maps water intake prompts to hydration', () {
      final result = matcher.match(
        'Always forget to drink water and feel dehydrated',
        _templates,
      );
      expect(result.template?.id, 'hydration-daily-mastery-v1');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps stress and anxiety prompts to mental', () {
      final result = matcher.match(
        'Feeling overwhelmed and anxious, want calm breathing resets',
        _templates,
      );
      expect(result.template?.id, 'mental-mindful-breathing-reset-v1');
      expect(result.isHighConfidence, isTrue);
    });

    test('maps dry scalp and hairfall prompts to haircare', () {
      final result = matcher.match(
        'Struggling with dry scalp and dandruff',
        _templates,
      );
      expect(result.template?.id, 'haircare-scalp-routine-v1');
      expect(result.isHighConfidence, isTrue);
    });

    test(
      'uses lexical overlap to pick hostel nutrition over generic meals',
      () {
        final result = matcher.match(
          'Need healthy hostel meals with better protein',
          _templates,
        );
        expect(result.template?.id, 'nutrition-hostel-meals-v1');
        expect(result.isHighConfidence, isTrue);
      },
    );
  });

  group('FallbackMatcher edge cases and bounds', () {
    test('returns empty result when template list is empty', () {
      final result = matcher.match('Fix my sleep schedule', const <Roadmap>[]);
      expect(result.hasMatch, isFalse);
      expect(result.template, isNull);
      expect(result.confidence, 0.0);
    });

    test('returns zero confidence when prompt is empty or unrelated', () {
      expect(matcher.match('', _templates).hasMatch, isFalse);
      final nonsense = matcher.match('qqzzxxyy blarg flibber', _templates);
      expect(nonsense.hasMatch, isFalse);
      expect(nonsense.isUsableMatch, isFalse);
      expect(nonsense.confidence, 0.0);

      final unrelated = matcher.match(
        'Repair my bicycle chain in the garage',
        _templates,
      );
      expect(unrelated.hasMatch, isFalse);
      expect(unrelated.isUsableMatch, isFalse);
      expect(unrelated.confidence, 0.0);
    });

    test('maps inflected words and contextual phrases cleanly', () {
      final sleeping = matcher.match(
        'Trouble sleeping late and waking up tired',
        _templates,
      );
      expect(sleeping.template?.id, 'sleep-circadian-reset-v1');
      expect(sleeping.isUsableMatch, isTrue);

      final cramming = matcher.match(
        'Stop cramming before final exams',
        _templates,
      );
      expect(cramming.template?.id, 'study-focus-v1');

      final overthinking = matcher.match(
        'Overthinking makes me anxious before bed',
        _templates,
      );
      expect(overthinking.matchedCategories, contains('mental'));

      final screenTime = matcher.match(
        'Reduce late evening screen time for my eyes',
        _templates,
      );
      expect(screenTime.template?.id, 'eyecare-screen-break-reset-v1');
    });

    test('matches keywords inside template phase and task titles', () {
      final wellnessOnly = <Roadmap>[
        Roadmap(
          id: 'wellness-eye-comfort-v1',
          title: 'Daily Comfort Habit',
          category: 'wellness',
          description: 'Gentle breaks during long laptop sessions.',
          estimatedDurationWeeks: 2,
          phases: const <Phase>[
            Phase(
              phaseNumber: 1,
              title: 'Morning Eye Hydration',
              durationWeeks: 1,
              tasks: <Task>[
                Task(
                  taskId: 't1',
                  title: '20-20-20 Screen Break Blinking',
                  durationMinutes: 5,
                ),
              ],
            ),
          ],
        ),
      ];

      final match = matcher.match(
        'Screen break for tired blinking eyes',
        wellnessOnly,
      );
      expect(match.hasMatch, isTrue);
      expect(match.template?.id, 'wellness-eye-comfort-v1');
    });

    test(
      'matchOrDefault returns general wellness template on unknown text',
      () {
        final result = matcher.matchOrDefault(
          'qqzzxxyy blarg flibber',
          _templates,
        );
        expect(result.hasMatch, isTrue);
        expect(result.template?.id, 'wellness-healthier-life-v1');
        expect(result.confidence, inInclusiveRange(0.0, 1.0));
      },
    );

    test('normalizes 3:00 am clock notation and new synonyms cleanly', () {
      final clockResult = matcher.match(
        'Waking up at 3:00 am with sleepless nights',
        _templates,
      );
      expect(clockResult.template?.id, 'sleep-circadian-reset-v1');
      expect(clockResult.matchedTokens, contains('3 am'));

      final dotNotation = matcher.match(
        'Wide awake at 3 a.m. every night',
        _templates,
      );
      expect(dotNotation.template?.id, 'sleep-circadian-reset-v1');
      expect(dotNotation.matchedTokens, contains('3 am'));

      final ranked = matcher.rankedMatches(
        'Need cardio and yoga workout to build strength',
        _templates,
        experienceLevel: 'beginner',
      );
      expect(ranked.length, greaterThanOrEqualTo(2));
      expect(
        ranked.first.confidence,
        greaterThanOrEqualTo(ranked[1].confidence),
      );
      expect(ranked.first.template?.id, 'fitness-beginner-bodyweight-v1');
    });

    test('uses environment preference as a gentle tie-breaker', () {
      final gymTemplates = <Roadmap>[
        _template(
          id: 'fitness-home-bodyweight-v1',
          title: 'Home Bodyweight Strength',
          category: 'fitness',
          description: 'No equipment home workout.',
        ),
        _template(
          id: 'fitness-gym-strength-v1',
          title: 'Gym Barbell Strength',
          category: 'fitness',
          description: 'Structured gym workout routine.',
        ),
      ];

      final homeMatch = matcher.match(
        'Build daily fitness and strength',
        gymTemplates,
        environment: 'home_no_equipment',
      );
      expect(homeMatch.template?.id, 'fitness-home-bodyweight-v1');

      final gymMatch = matcher.match(
        'Build daily fitness and strength',
        gymTemplates,
        environment: 'gym',
      );
      expect(gymMatch.template?.id, 'fitness-gym-strength-v1');
    });

    test('always keeps confidence within [0.0, 1.0]', () {
      final saturated = matcher.match(
        'sleep insomnia 3 am bedtime circadian midnight nap rest tired groggy snooze',
        _templates,
        experienceLevel: 'beginner',
        dailyAvailableMinutes: 30,
      );
      expect(saturated.confidence, inInclusiveRange(0.0, 1.0));
    });

    test(
      'rejects unrelated sentences containing only a single weak context word',
      () {
        final chairPrompt = matcher.match(
          'Paint my wooden chair blue on Tuesday afternoon',
          _templates,
        );
        expect(chairPrompt.hasMatch, isFalse);
        expect(chairPrompt.meetsThreshold, isFalse);
        expect(
          chairPrompt.confidence,
          lessThan(FallbackMatcher.minimumConfidenceThreshold),
        );

        final morningPrompt = matcher.match(
          'Fixed my bicycle tire in the morning before work',
          _templates,
        );
        expect(morningPrompt.hasMatch, isFalse);
        expect(morningPrompt.meetsThreshold, isFalse);
      },
    );

    test('rejects prompts consisting only of stop words', () {
      final stopOnly = matcher.match(
        '   get my a for the plan routine with you   ',
        _templates,
      );
      expect(stopOnly.hasMatch, isFalse);
      expect(stopOnly.confidence, 0.0);
    });

    test('is deterministic for identical prompts and preferences', () {
      const prompt = 'Fix 3 am insomnia and neck pain at my desk';
      final a = matcher.rankedMatches(
        prompt,
        _templates,
        experienceLevel: 'beginner',
        dailyAvailableMinutes: 20,
        environment: 'home_no_equipment',
      );
      final b = matcher.rankedMatches(
        prompt,
        _templates,
        experienceLevel: 'beginner',
        dailyAvailableMinutes: 20,
        environment: 'home_no_equipment',
      );
      expect(a.length, b.length);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].template?.id, b[i].template?.id);
        expect(a[i].confidence, b[i].confidence);
      }
    });

    test('ranks dominant topic first on ambiguous multi-topic prompts', () {
      final ergonomicsDominant = matcher.match(
        'Stiff neck pain and back slouch sitting at my desk every morning',
        _templates,
      );
      expect(
        ergonomicsDominant.template?.id,
        'ergonomics-desk-posture-reset-v1',
      );
      expect(ergonomicsDominant.matchedCategories.first, 'ergonomics');
      expect(
        ergonomicsDominant.matchedCategories.length,
        greaterThanOrEqualTo(2),
      );
    });

    test('confidence increases with richer matching wellness evidence', () {
      final weakOnly = matcher.rankedMatches(
        'Change something every morning',
        _templates,
      );
      final singleCore = matcher.match('Improve my sleep quality', _templates);
      final multiPhrase = matcher.match(
        'Fix my 3 am insomnia and late night sleep schedule',
        _templates,
      );

      final weakScore = weakOnly.isEmpty ? 0.0 : weakOnly.first.confidence;
      expect(singleCore.confidence, greaterThan(weakScore));
      expect(multiPhrase.confidence, greaterThan(singleCore.confidence));
    });

    test('prefers everyday meals over hostel meals when hostel is omitted', () {
      final homeMeals = matcher.match(
        'Build a balanced everyday meals eating habit',
        _templates,
      );
      expect(homeMeals.template?.id, 'nutrition-everyday-meals-v1');
      expect(homeMeals.isHighConfidence, isTrue);
    });
  });
}
