import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/models/roadmap.dart';

/// Output from matching a natural-language goal prompt against curated templates.
@immutable
class FallbackMatchResult {
  const FallbackMatchResult({
    required this.template,
    required this.confidence,
    this.matchedCategories = const <String>[],
    this.matchedTokens = const <String>[],
  });

  static const FallbackMatchResult empty = FallbackMatchResult(
    template: null,
    confidence: 0.0,
  );

  final Roadmap? template;
  final double confidence;
  final List<String> matchedCategories;
  final List<String> matchedTokens;

  bool get hasMatch => template != null;

  bool get meetsThreshold =>
      hasMatch && confidence >= FallbackMatcher.minimumConfidenceThreshold;

  bool get isUsableMatch => meetsThreshold;

  bool get isHighConfidence =>
      hasMatch && confidence >= FallbackMatcher.highConfidenceThreshold;

  String? get primaryCategory =>
      matchedCategories.isNotEmpty ? matchedCategories.first : null;
}

/// Tokenizes user prompts and ranks bundled curated [Roadmap] templates using
/// wellness synonym mapping and lexical overlap.
class FallbackMatcher {
  const FallbackMatcher();

  static const double minimumConfidenceThreshold = 0.30;
  static const double highConfidenceThreshold = 0.65;

  /// Generic everyday words that provide mild context alongside core wellness
  /// signals without triggering confident matches on unrelated prompts alone.
  static const Set<String> _weakContextTokens = <String>{
    'morning',
    'night',
    'rest',
    'tired',
    'chair',
    'sitting',
    'food',
    'eat',
    'eating',
    'walk',
    'walking',
    'run',
    'running',
    'steps',
    'screen',
    'laptop',
    'monitor',
    'energy',
    'habit',
    'habits',
    'healthy',
    'lifestyle',
    'wellness',
  };

  static const Set<String> _stopWords = <String>{
    'a',
    'an',
    'and',
    'are',
    'as',
    'at',
    'be',
    'but',
    'by',
    'can',
    'do',
    'for',
    'from',
    'get',
    'have',
    'help',
    'how',
    'i',
    'in',
    'into',
    'is',
    'it',
    'just',
    'make',
    'me',
    'more',
    'my',
    'need',
    'of',
    'on',
    'or',
    'our',
    'plan',
    'routine',
    'so',
    'start',
    'that',
    'the',
    'this',
    'to',
    'up',
    'want',
    'way',
    'with',
    'you',
    'your',
  };

  /// Multi-word phrases checked before single-token normalization.
  static const Map<String, String> _phraseCategories = <String, String>{
    '3 am': 'sleep',
    '3am': 'sleep',
    '2 am': 'sleep',
    '4 am': 'sleep',
    'late night': 'sleep',
    'wake up': 'sleep',
    'fall asleep': 'sleep',
    'wind down': 'sleep',
    'lower back': 'ergonomics',
    'neck pain': 'ergonomics',
    'back pain': 'ergonomics',
    'sitting all day': 'ergonomics',
    'eye strain': 'eyecare',
    'blue light': 'eyecare',
    'screen break': 'eyecare',
    'dry eyes': 'eyecare',
    'drink water': 'hydration',
    'dry skin': 'skincare',
    'oily skin': 'skincare',
    'dry scalp': 'haircare',
    'hair fall': 'haircare',
    'balanced meal': 'nutrition',
    'balanced meals': 'nutrition',
    'hostel food': 'nutrition',
    'healthy eating': 'nutrition',
    'couch to 5k': 'fitness',
    'body weight': 'fitness',
    'stress relief': 'mental',
    'calm down': 'mental',
    'deep breath': 'mental',
    'deep breathing': 'mental',
    'screen time': 'eyecare',
    'eye fatigue': 'eyecare',
    'water intake': 'hydration',
    'study habits': 'study',
    'muscle strength': 'fitness',
    'flaky scalp': 'haircare',
    'clogged pores': 'skincare',
    'late dinner': 'nutrition',
    'junk food': 'nutrition',
  };

  static const Map<String, String> _tokenCategories = <String, String>{
    // Sleep
    'sleep': 'sleep',
    'sleeping': 'sleep',
    'insomnia': 'sleep',
    'bedtime': 'sleep',
    'bed': 'sleep',
    'midnight': 'sleep',
    'circadian': 'sleep',
    'nap': 'sleep',
    'rest': 'sleep',
    'tired': 'sleep',
    'drowsy': 'sleep',
    'groggy': 'sleep',
    'snooze': 'sleep',
    'oversleep': 'sleep',
    'sleepless': 'sleep',
    'night': 'sleep',
    'unwind': 'sleep',
    'melatonin': 'sleep',

    // Skincare
    'skin': 'skincare',
    'skincare': 'skincare',
    'pimple': 'skincare',
    'pimples': 'skincare',
    'acne': 'skincare',
    'breakout': 'skincare',
    'breakouts': 'skincare',
    'blemish': 'skincare',
    'cleanser': 'skincare',
    'moisturizer': 'skincare',
    'sunscreen': 'skincare',
    'spf': 'skincare',
    'pore': 'skincare',
    'pores': 'skincare',
    'blackhead': 'skincare',
    'blackheads': 'skincare',
    'glow': 'skincare',

    // Fitness
    'fitness': 'fitness',
    'fit': 'fitness',
    'workout': 'fitness',
    'workouts': 'fitness',
    'gym': 'fitness',
    'exercise': 'fitness',
    'exercises': 'fitness',
    'strength': 'fitness',
    'muscle': 'fitness',
    'cardio': 'fitness',
    'yoga': 'fitness',
    'run': 'fitness',
    'running': 'fitness',
    'jog': 'fitness',
    'jogging': 'fitness',
    '5k': 'fitness',
    'stretch': 'fitness',
    'stretching': 'fitness',
    'mobility': 'fitness',
    'bodyweight': 'fitness',
    'pushup': 'fitness',
    'pushups': 'fitness',
    'plank': 'fitness',
    'squat': 'fitness',
    'squats': 'fitness',
    'walk': 'fitness',
    'walking': 'fitness',
    'steps': 'fitness',
    'stamina': 'fitness',

    // Study
    'study': 'study',
    'studying': 'study',
    'focus': 'study',
    'exam': 'study',
    'exams': 'study',
    'revision': 'study',
    'revise': 'study',
    'homework': 'study',
    'assignment': 'study',
    'assignments': 'study',
    'lecture': 'study',
    'pomodoro': 'study',
    'procrastinate': 'study',
    'procrastinating': 'study',
    'procrastination': 'study',
    'concentration': 'study',
    'concentrate': 'study',
    'memorize': 'study',
    'semester': 'study',
    'cramming': 'study',
    'overthinking': 'mental',

    // Ergonomics
    'ergonomics': 'ergonomics',
    'ergonomic': 'ergonomics',
    'neck': 'ergonomics',
    'desk': 'ergonomics',
    'posture': 'ergonomics',
    'spine': 'ergonomics',
    'slouch': 'ergonomics',
    'slouching': 'ergonomics',
    'chair': 'ergonomics',
    'sitting': 'ergonomics',
    'shoulder': 'ergonomics',
    'shoulders': 'ergonomics',
    'wrist': 'ergonomics',
    'stiff': 'ergonomics',
    'stiffness': 'ergonomics',

    // Hydration
    'hydration': 'hydration',
    'hydrate': 'hydration',
    'hydrated': 'hydration',
    'dehydrated': 'hydration',
    'water': 'hydration',
    'thirsty': 'hydration',
    'bottle': 'hydration',
    'fluid': 'hydration',
    'fluids': 'hydration',

    // Mental wellness
    'mental': 'mental',
    'stress': 'mental',
    'stressed': 'mental',
    'anxiety': 'mental',
    'anxious': 'mental',
    'overwhelmed': 'mental',
    'calm': 'mental',
    'breathe': 'mental',
    'breathing': 'mental',
    'mindful': 'mental',
    'mindfulness': 'mental',
    'journal': 'mental',
    'journaling': 'mental',
    'mood': 'mental',
    'burnout': 'mental',
    'meditate': 'mental',
    'meditation': 'mental',

    // Nutrition
    'nutrition': 'nutrition',
    'diet': 'nutrition',
    'meal': 'nutrition',
    'meals': 'nutrition',
    'food': 'nutrition',
    'hostel': 'nutrition',
    'mess': 'nutrition',
    'protein': 'nutrition',
    'veggies': 'nutrition',
    'vegetables': 'nutrition',
    'breakfast': 'nutrition',
    'lunch': 'nutrition',
    'dinner': 'nutrition',
    'junk': 'nutrition',
    'eat': 'nutrition',
    'eating': 'nutrition',

    // Haircare
    'hair': 'haircare',
    'haircare': 'haircare',
    'scalp': 'haircare',
    'dandruff': 'haircare',
    'hairfall': 'haircare',
    'shampoo': 'haircare',
    'conditioner': 'haircare',
    'frizz': 'haircare',

    // Eyecare
    'eye': 'eyecare',
    'eyes': 'eyecare',
    'eyecare': 'eyecare',
    'eyestrain': 'eyecare',
    'screen': 'eyecare',
    'screens': 'eyecare',
    'laptop': 'eyecare',
    'monitor': 'eyecare',
    'blink': 'eyecare',
    'blurry': 'eyecare',

    // General wellness
    'wellness': 'wellness',
    'habit': 'wellness',
    'habits': 'wellness',
    'healthy': 'wellness',
    'lifestyle': 'wellness',
    'morning': 'wellness',
    'energy': 'wellness',
  };

  /// Splits [prompt] into normalized meaningful lowercase tokens and known bigrams.
  List<String> tokenize(String prompt) {
    final normalized = prompt
        .toLowerCase()
        .replaceAllMapped(
          RegExp(
            r'\b([1-9]|1[0-2])\s*(?::00\s*)?(a\.m\.|p\.m\.|am|pm)(?![a-z0-9])',
          ),
          (m) => '${m.group(1)} ${m.group(2)!.replaceAll('.', '')}',
        )
        .replaceAll(RegExp(r"['’]"), '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (normalized.isEmpty) return const <String>[];

    final rawTokens = normalized
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toList();

    final seen = <String>{};
    final tokens = <String>[];

    void addToken(String value) {
      if (value.isEmpty || _stopWords.contains(value)) return;
      if (seen.add(value)) tokens.add(value);
    }

    for (var i = 0; i < rawTokens.length; i++) {
      final current = rawTokens[i];
      if (i + 1 < rawTokens.length) {
        final bigram = '$current ${rawTokens[i + 1]}';
        if (_phraseCategories.containsKey(bigram)) {
          addToken(bigram);
        }
      }
      addToken(current);
      if (current.length > 3 && current.endsWith('s')) {
        final singular = current.substring(0, current.length - 1);
        if (_tokenCategories.containsKey(singular)) {
          addToken(singular);
        }
      }
      if (current.length > 5 && current.endsWith('ing')) {
        final stem = current.substring(0, current.length - 3);
        if (_tokenCategories.containsKey(stem)) {
          addToken(stem);
        } else if (_tokenCategories.containsKey('${stem}e')) {
          addToken('${stem}e');
        }
      }
      if (current.length > 4 && current.endsWith('ed')) {
        final stem = current.substring(0, current.length - 2);
        if (_tokenCategories.containsKey(stem)) {
          addToken(stem);
        } else if (_tokenCategories.containsKey('${stem}e')) {
          addToken('${stem}e');
        }
      }
    }

    return tokens;
  }

  /// Finds the best matching curated template meeting [minimumConfidenceThreshold].
  /// Returns a result with `template == null` when confidence is insufficient.
  FallbackMatchResult match(
    String prompt,
    List<Roadmap> templates, {
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    final ranked = rankedMatches(
      prompt,
      templates,
      experienceLevel: experienceLevel,
      dailyAvailableMinutes: dailyAvailableMinutes,
      environment: environment,
    );
    if (ranked.isEmpty) return FallbackMatchResult.empty;

    final best = ranked.first;
    if (best.confidence < minimumConfidenceThreshold) {
      return FallbackMatchResult(
        template: null,
        confidence: best.confidence,
        matchedCategories: best.matchedCategories,
        matchedTokens: best.matchedTokens,
      );
    }
    return best;
  }

  /// Returns all matching curated templates sorted from highest to lowest score.
  List<FallbackMatchResult> rankedMatches(
    String prompt,
    List<Roadmap> templates, {
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    if (templates.isEmpty) return const <FallbackMatchResult>[];

    final tokens = tokenize(prompt);
    if (tokens.isEmpty) return const <FallbackMatchResult>[];

    final categoryScores = <String, double>{};
    final matchedTokens = <String>[];

    for (final token in tokens) {
      final category = _phraseCategories[token] ?? _tokenCategories[token];
      if (category != null) {
        final double weight;
        if (token.contains(' ')) {
          weight = 1.5;
        } else if (_weakContextTokens.contains(token)) {
          weight = 0.45;
        } else {
          weight = 1.0;
        }
        categoryScores.update(
          category,
          (value) => value + weight,
          ifAbsent: () => weight,
        );
        matchedTokens.add(token);
      }
    }

    final totalCategoryWeight = categoryScores.values.fold<double>(
      0,
      (sum, value) => sum + value,
    );

    final sortedCategories = categoryScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final unmodifiableCategories = List<String>.unmodifiable(
      sortedCategories.map((entry) => entry.key),
    );
    final unmodifiableTokens = List<String>.unmodifiable(matchedTokens);

    final results = <FallbackMatchResult>[];
    for (final roadmap in templates) {
      final score = _scoreTemplate(
        roadmap: roadmap,
        tokens: tokens,
        categoryScores: categoryScores,
        totalCategoryWeight: totalCategoryWeight,
        experienceLevel: experienceLevel,
        dailyAvailableMinutes: dailyAvailableMinutes,
        environment: environment,
      );
      if (score > 0.0) {
        results.add(
          FallbackMatchResult(
            template: roadmap,
            confidence: score.clamp(0.0, 1.0),
            matchedCategories: unmodifiableCategories,
            matchedTokens: unmodifiableTokens,
          ),
        );
      }
    }

    results.sort((a, b) => b.confidence.compareTo(a.confidence));
    return List<FallbackMatchResult>.unmodifiable(results);
  }

  /// Always returns a fallback template when [templates] is non-empty, choosing
  /// the best match or a general wellness template if the prompt has zero hits.
  FallbackMatchResult matchOrDefault(
    String prompt,
    List<Roadmap> templates, {
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    if (templates.isEmpty) return FallbackMatchResult.empty;

    final directMatch = match(
      prompt,
      templates,
      experienceLevel: experienceLevel,
      dailyAvailableMinutes: dailyAvailableMinutes,
      environment: environment,
    );
    if (directMatch.hasMatch) return directMatch;

    final generalFallback = templates.firstWhere(
      (roadmap) => roadmap.category.trim().toLowerCase() == 'wellness',
      orElse: () => templates.first,
    );

    return FallbackMatchResult(
      template: generalFallback,
      confidence: 0.25,
      matchedCategories: <String>[generalFallback.category.toLowerCase()],
    );
  }

  double _scoreTemplate({
    required Roadmap roadmap,
    required List<String> tokens,
    required Map<String, double> categoryScores,
    required double totalCategoryWeight,
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    final categoryKey = roadmap.category.trim().toLowerCase();
    final categoryWeight = categoryScores[categoryKey] ?? 0.0;

    final titleText = '${roadmap.title} ${roadmap.id.replaceAll('-', ' ')}';
    final titleWords = _extractSearchWords(titleText);
    final phaseText = roadmap.phases
        .map(
          (phase) =>
              '${phase.title} ${phase.tasks.map((task) => task.title).join(' ')}',
        )
        .join(' ');
    final milestoneText = roadmap.milestones.map((m) => m.title).join(' ');
    final searchableFullText =
        '$titleText ${roadmap.description} ${roadmap.targetAudience} $phaseText $milestoneText'
            .toLowerCase();
    final bodyWords = _extractSearchWords(
      '${roadmap.description} ${roadmap.targetAudience} $phaseText $milestoneText',
    );

    var phraseHits = 0;
    var titleHits = 0;
    var bodyHits = 0;
    for (final token in tokens) {
      if (token.contains(' ')) {
        if (searchableFullText.contains(token)) {
          phraseHits++;
        }
        continue;
      }
      if (titleWords.contains(token)) {
        titleHits++;
      } else if (bodyWords.contains(token)) {
        bodyHits++;
      }
    }

    if (categoryWeight == 0.0 &&
        phraseHits == 0 &&
        titleHits == 0 &&
        bodyHits == 0) {
      return 0.0;
    }

    // Measure both absolute strength of matched category signals and how
    // focused the prompt is on this category (prevents single generic words
    // from scoring high).
    final signalStrength = (categoryWeight / 1.8).clamp(0.0, 1.0).toDouble();
    final categoryShare = totalCategoryWeight > 0
        ? (categoryWeight / totalCategoryWeight) *
              categoryWeight.clamp(0.0, 1.0)
        : 0.0;
    final categoryScore = (signalStrength * 0.44) + (categoryShare * 0.24);

    final lexicalSignal =
        ((phraseHits * 0.16) + (titleHits * 0.10) + (bodyHits * 0.04))
            .clamp(0.0, 0.36)
            .toDouble();

    final baseEvidence =
        categoryWeight +
        (phraseHits * 0.8) +
        (titleHits * 0.5) +
        (bodyHits * 0.25);

    var boost = 0.0;
    if (baseEvidence >= 0.75) {
      if (experienceLevel != null &&
          roadmap.targetAudience.toLowerCase().contains(
            experienceLevel.trim().toLowerCase(),
          )) {
        boost += 0.04;
      }

      if (dailyAvailableMinutes != null &&
          dailyAvailableMinutes > 0 &&
          roadmap.phases.isNotEmpty) {
        final firstTasks = roadmap.phases.first.tasks;
        if (firstTasks.isNotEmpty) {
          final avgMinutes =
              firstTasks.fold<int>(0, (sum, t) => sum + t.durationMinutes) /
              firstTasks.length;
          if (avgMinutes <= dailyAvailableMinutes + 5) {
            boost += 0.02;
          }
        }
      }

      if (environment != null && environment.trim().isNotEmpty) {
        final env = environment.trim().toLowerCase();
        final metaText =
            '${roadmap.id} ${roadmap.title} ${roadmap.description} ${roadmap.targetAudience}'
                .toLowerCase();
        if (env == 'home_no_equipment' &&
            (metaText.contains('bodyweight') ||
                metaText.contains('home') ||
                metaText.contains('no equipment'))) {
          boost += 0.02;
        } else if (env == 'gym' && metaText.contains('gym')) {
          boost += 0.02;
        } else if (env == 'home_basic_gear' &&
            (metaText.contains('home') || metaText.contains('resistance'))) {
          boost += 0.02;
        }
      }
    }

    return (categoryScore + lexicalSignal + boost).clamp(0.0, 1.0).toDouble();
  }

  Set<String> _extractSearchWords(String text) {
    final words = <String>{};
    for (final word
        in text
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
            .split(' ')) {
      if (word.length < 2 || _stopWords.contains(word)) continue;
      words.add(word);
      if (word.length > 3 && word.endsWith('s')) {
        words.add(word.substring(0, word.length - 1));
      }
    }
    return words;
  }
}

/// Riverpod provider exposing [FallbackMatcher].
final fallbackMatcherProvider = Provider<FallbackMatcher>((ref) {
  return const FallbackMatcher();
});
