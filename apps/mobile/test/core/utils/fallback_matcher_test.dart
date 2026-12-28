import 'package:bloompath/core/utils/fallback_matcher.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:flutter_test/flutter_test.dart';

Roadmap _roadmap({
  required String id,
  required String title,
  required String category,
  String description = '',
  String targetAudience = '',
  List<String> taskTitles = const <String>[],
  int durationMinutes = 15,
}) {
  return Roadmap.fromJson(<String, dynamic>{
    'id': id,
    'title': title,
    'category': category,
    'description': description,
    'targetAudience': targetAudience,
    'estimatedDurationWeeks': 2,
    'safetyDisclaimer': 'General wellness guidance only.',
    'phases': <Map<String, dynamic>>[
      <String, dynamic>{
        'phaseNumber': 1,
        'title': 'Phase 1',
        'tasks': <Map<String, dynamic>>[
          for (var i = 0; i < taskTitles.length; i++)
            <String, dynamic>{
              'taskId': '$id-t$i',
              'title': taskTitles[i],
              'durationMinutes': durationMinutes,
            },
        ],
      },
    ],
  });
}

final List<Roadmap> _catalog = <Roadmap>[
  _roadmap(
    id: 'sleep-circadian-reset-v1',
    title: '2-Week Circadian Sleep Reset',
    category: 'sleep',
    description:
        'Reset your circadian rhythm, bedtime, and morning wake anchor.',
    targetAudience: 'Night owls struggling with irregular sleep schedules',
    taskTitles: <String>['Morning Sunlight', 'Evening Screen Dimming'],
  ),
  _roadmap(
    id: 'skincare-acne-safe-routine-v1',
    title: '2-Week Acne-Safe Skincare Reset',
    category: 'skincare',
    description:
        'Gentle cleanser, moisturizer, and SPF for breakout-prone skin.',
    targetAudience: 'Beginners managing oily or acne-prone skin',
    taskTitles: <String>['Gentle Face Wash', 'Daily Sunscreen'],
  ),
  _roadmap(
    id: 'fitness-beginner-bodyweight-v1',
    title: '2-Week Beginner Bodyweight Strength Plan',
    category: 'fitness',
    description: 'Home no equipment bodyweight workout for beginners.',
    targetAudience: 'Beginners working out at home with no equipment',
    taskTitles: <String>['Incline Pushups', 'Bodyweight Squats'],
    durationMinutes: 20,
  ),
  _roadmap(
    id: 'fitness-couch-to-5k-v1',
    title: '8-Week Couch to 5K',
    category: 'fitness',
    description: 'Gradual run-walk endurance plan to complete your first 5K.',
    targetAudience: 'Beginners training for a 5K run',
    taskTitles: <String>['Interval Jog', 'Cooldown Walk'],
    durationMinutes: 30,
  ),
  _roadmap(
    id: 'study-focus-v1',
    title: 'Study Focus Plan',
    category: 'study',
    description:
        'Deep work blocks and exam revision habits without distraction.',
    targetAudience: 'Students preparing for semester exams',
    taskTitles: <String>['Pomodoro Study Block', 'Recall Review'],
  ),
  _roadmap(
    id: 'ergonomics-desk-posture-reset-v1',
    title: '2-Week Desk Ergonomics & Posture Reset',
    category: 'ergonomics',
    description:
        'Relieve neck, shoulder, and lower back tension from desk work.',
    targetAudience: 'Students and desk workers sitting at laptops',
    taskTitles: <String>['Chin Tucks', 'Desk Setup Check'],
  ),
  _roadmap(
    id: 'eyecare-screen-break-reset-v1',
    title: '2-Week Screen & Eye Strain Reset',
    category: 'eyecare',
    description: '20-20-20 breaks to soothe dry eyes and digital eye strain.',
    targetAudience: 'Heavy screen and monitor users',
    taskTitles: <String>['20-20-20 Eye Break', 'Blink Reset'],
  ),
  _roadmap(
    id: 'haircare-scalp-routine-v1',
    title: '2-Week Scalp & Hair Care Basics',
    category: 'haircare',
    description:
        'Gentle scalp cleansing and oiling routine for dandruff and hair fall.',
    taskTitles: <String>['Gentle Scalp Massage'],
  ),
  _roadmap(
    id: 'hydration-daily-mastery-v1',
    title: '2-Week Daily Hydration Mastery',
    category: 'hydration',
    description: 'Build consistent daily water intake habits.',
    taskTitles: <String>['Morning Glass of Water', 'Refill Bottle'],
  ),
  _roadmap(
    id: 'nutrition-everyday-meals-v1',
    title: '2-Week Everyday Balanced Meals',
    category: 'nutrition',
    description:
        'Simple balanced protein and produce habits for everyday meals.',
    taskTitles: <String>['Balanced Lunch Plate'],
  ),
  _roadmap(
    id: 'nutrition-hostel-meals-v1',
    title: '2-Week Hostel Nutrition Reset',
    category: 'nutrition',
    description:
        'Practical healthy eating upgrades for college hostel mess food.',
    taskTitles: <String>['Smart Hostel Breakfast'],
  ),
  _roadmap(
    id: 'mental-evening-journaling-v1',
    title: '2 Weeks of Evening Journaling',
    category: 'mental',
    description:
        'Unwind stress and clear your mind with short evening journaling.',
    taskTitles: <String>['5-Minute Gratitude Journal'],
  ),
  _roadmap(
    id: 'mental-mindful-breathing-reset-v1',
    title: '2-Week Mindful Breathing & Focus Reset',
    category: 'mental',
    description: 'Box breathing and mindfulness breaks to calm anxiety.',
    taskTitles: <String>['Box Breathing Session'],
  ),
  _roadmap(
    id: 'wellness-daily-walking-v1',
    title: 'Daily Walking Challenge',
    category: 'wellness',
    description: 'Build an easy daily walking habit for everyday energy.',
    taskTitles: <String>['15-Minute Walk'],
  ),
];

void main() {
  group('FallbackMatcher', () {
    test(
      'maps insomnia and 3 am prompts to sleep template with high confidence',
      () {
        final result = FallbackMatcher.match(
          prompt: 'I have bad insomnia and stay awake until 3 am every night',
          templates: _catalog,
        );

        expect(result, isNotNull);
        expect(result!.roadmap.id, 'sleep-circadian-reset-v1');
        expect(result.inferredCategory, RoadmapCategory.sleep);
        expect(result.isHighConfidence, isTrue);
        expect(result.matchedSignals, contains('insomnia'));
      },
    );

    test('maps pimples and acne prompts to skincare template', () {
      final result = FallbackMatcher.match(
        prompt: 'Help me clear stubborn pimples and oily acne breakouts',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'skincare-acne-safe-routine-v1');
      expect(result.inferredCategory, RoadmapCategory.skincare);
      expect(result.isHighConfidence, isTrue);
    });

    test('maps workout and gym prompts to fitness template', () {
      final result = FallbackMatcher.match(
        prompt: 'I want a beginner bodyweight workout routine without gym gear',
        templates: _catalog,
        experienceLevel: 'beginner',
        environment: 'home_no_equipment',
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'fitness-beginner-bodyweight-v1');
      expect(result.inferredCategory, RoadmapCategory.fitness);
      expect(result.isHighConfidence, isTrue);
    });

    test('maps focus and exam prompts to study template', () {
      final result = FallbackMatcher.match(
        prompt:
            'Need better focus and revision discipline for my semester exams',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'study-focus-v1');
      expect(result.inferredCategory, RoadmapCategory.study);
      expect(result.isHighConfidence, isTrue);
    });

    test('maps neck and desk prompts to ergonomics template', () {
      final result = FallbackMatcher.match(
        prompt:
            'My neck and shoulders hurt from sitting at my laptop desk all day',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'ergonomics-desk-posture-reset-v1');
      expect(result.inferredCategory, RoadmapCategory.ergonomics);
      expect(result.isHighConfidence, isTrue);
    });

    test('maps dry eyes and screen time prompts to eyecare template', () {
      final result = FallbackMatcher.match(
        prompt: 'Too much screen time is giving me dry eyes and eye strain',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'eyecare-screen-break-reset-v1');
      expect(result.inferredCategory, RoadmapCategory.eyecare);
      expect(result.confidence, greaterThanOrEqualTo(0.65));
    });

    test('maps hair fall and dandruff prompts to haircare template', () {
      final result = FallbackMatcher.match(
        prompt:
            'Looking for a gentle scalp plan to reduce dandruff and hair fall',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'haircare-scalp-routine-v1');
      expect(result.inferredCategory, RoadmapCategory.haircare);
    });

    test('maps water and dehydration prompts to hydration template', () {
      final result = FallbackMatcher.match(
        prompt: 'I forget to drink water and feel dehydrated every afternoon',
        templates: _catalog,
      );

      expect(result, isNotNull);
      expect(result!.roadmap.id, 'hydration-daily-mastery-v1');
      expect(result.inferredCategory, RoadmapCategory.hydration);
    });

    test(
      'distinguishes hostel nutrition from generic nutrition via lexical overlap',
      () {
        final result = FallbackMatcher.match(
          prompt: 'How can I eat healthier meals with college hostel mess food',
          templates: _catalog,
        );

        expect(result, isNotNull);
        expect(result!.roadmap.id, 'nutrition-hostel-meals-v1');
        expect(result.inferredCategory, RoadmapCategory.nutrition);
      },
    );

    test(
      'distinguishes Couch to 5K from bodyweight strength inside fitness',
      () {
        final result = FallbackMatcher.match(
          prompt: 'I want to start running and finish my first 5k race',
          templates: _catalog,
        );

        expect(result, isNotNull);
        expect(result!.roadmap.id, 'fitness-couch-to-5k-v1');
        expect(result.inferredCategory, RoadmapCategory.fitness);
      },
    );

    test(
      'distinguishes evening journaling from mindful breathing inside mental',
      () {
        final result = FallbackMatcher.match(
          prompt: 'Reduce stress with an evening journaling habit before bed',
          templates: _catalog,
        );

        expect(result, isNotNull);
        expect(result!.roadmap.id, 'mental-evening-journaling-v1');
        expect(result.inferredCategory, RoadmapCategory.mental);
      },
    );

    test(
      'uses user preferences as a gentle tie-breaker for matching duration and setup',
      () {
        final withPrefs = FallbackMatcher.match(
          prompt: 'Start a simple fitness workout habit',
          templates: <Roadmap>[
            _catalog[2], // beginner bodyweight, 20 min, home no equipment
            _catalog[3], // couch to 5k, 30 min
          ],
          experienceLevel: 'beginner',
          dailyAvailableMinutes: 20,
          environment: 'home_no_equipment',
        );

        expect(withPrefs, isNotNull);
        expect(withPrefs!.roadmap.id, 'fitness-beginner-bodyweight-v1');
      },
    );

    test(
      'matchAll returns results sorted descending with scores bounded in [0, 1]',
      () {
        final ranked = FallbackMatcher.matchAll(
          prompt: 'Fix my 3 am insomnia and sleep better',
          templates: _catalog,
        );

        expect(ranked.length, _catalog.length);
        for (var i = 0; i < ranked.length; i++) {
          expect(ranked[i].confidence, inInclusiveRange(0.0, 1.0));
          if (i > 0) {
            expect(
              ranked[i - 1].confidence,
              greaterThanOrEqualTo(ranked[i].confidence),
            );
          }
        }
      },
    );

    test(
      'returns low-confidence wellness fallback for unrecognized prompts',
      () {
        final result = FallbackMatcher.match(
          prompt: 'qqzzxx unknown gibberish 998877',
          templates: _catalog,
        );

        expect(result, isNotNull);
        expect(result!.isHighConfidence, isFalse);
        expect(result.confidence, lessThan(0.25));
        expect(result.roadmap.categoryType, RoadmapCategory.wellness);
      },
    );

    test('returns null and empty list when template catalog is empty', () {
      expect(
        FallbackMatcher.match(
          prompt: 'Help me sleep better at night',
          templates: const <Roadmap>[],
        ),
        isNull,
      );
      expect(
        FallbackMatcher.matchAll(
          prompt: 'Help me sleep better at night',
          templates: const <Roadmap>[],
        ),
        isEmpty,
      );
    });
  });
}
