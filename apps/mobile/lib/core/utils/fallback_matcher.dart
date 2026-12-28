import 'package:flutter/foundation.dart';

import 'package:bloompath/models/roadmap.dart';

/// Ranked match returned by [FallbackMatcher] pairing a curated [Roadmap]
/// with its normalized confidence score (`0.0` to `1.0`) and matched signals.
@immutable
class FallbackMatchResult {
  const FallbackMatchResult({
    required this.roadmap,
    required this.confidence,
    required this.matchedSignals,
    this.inferredCategory,
  });

  final Roadmap roadmap;

  /// Normalized confidence score in `[0.0, 1.0]`.
  final double confidence;

  /// Human-readable tokens, phrases, or categories that contributed to the score.
  final List<String> matchedSignals;

  /// Dominant [RoadmapCategory] inferred from the user's prompt, if any.
  final RoadmapCategory? inferredCategory;

  /// Whether this match exceeds [FallbackMatcher.highConfidenceThreshold].
  bool get isHighConfidence =>
      confidence >= FallbackMatcher.highConfidenceThreshold;
}

/// Pure-Dart matcher that maps natural-language wellness prompts to the closest
/// curated [Roadmap] from `curatedTemplatesProvider`.
///
/// Used both to surface high-confidence reviewed templates and as a resilient
/// offline / rate-limit fallback when AI generation is unavailable.
class FallbackMatcher {
  const FallbackMatcher._();

  /// Minimum score considered a high-confidence curated template match.
  static const double highConfidenceThreshold = 0.65;

  static const Set<String> _stopWords = <String>{
    'a',
    'about',
    'after',
    'all',
    'am',
    'an',
    'and',
    'any',
    'are',
    'as',
    'at',
    'be',
    'because',
    'been',
    'before',
    'better',
    'build',
    'but',
    'by',
    'can',
    'could',
    'create',
    'day',
    'days',
    'do',
    'every',
    'feel',
    'feeling',
    'fix',
    'for',
    'from',
    'get',
    'getting',
    'goal',
    'good',
    'have',
    'help',
    'how',
    'i',
    'improve',
    'in',
    'into',
    'is',
    'it',
    'just',
    'keep',
    'like',
    'make',
    'me',
    'more',
    'my',
    'need',
    'of',
    'on',
    'or',
    'plan',
    'please',
    'really',
    'routine',
    'schedule',
    'should',
    'so',
    'some',
    'start',
    'stay',
    'stop',
    'that',
    'the',
    'this',
    'to',
    'too',
    'try',
    'up',
    'very',
    'want',
    'way',
    'week',
    'weeks',
    'with',
    'would',
    'your',
  };

  /// Multi-word wellness phrases normalized before single-word tokenization.
  static const Map<String, RoadmapCategory> _phraseToCategory =
      <String, RoadmapCategory>{
        '3 am': RoadmapCategory.sleep,
        '2 am': RoadmapCategory.sleep,
        '4 am': RoadmapCategory.sleep,
        'cant sleep': RoadmapCategory.sleep,
        'cannot sleep': RoadmapCategory.sleep,
        'fall asleep': RoadmapCategory.sleep,
        'stay asleep': RoadmapCategory.sleep,
        'wake up': RoadmapCategory.sleep,
        'night owl': RoadmapCategory.sleep,
        'sleep schedule': RoadmapCategory.sleep,
        'dark circles': RoadmapCategory.sleep,
        'eye strain': RoadmapCategory.eyecare,
        'dry eyes': RoadmapCategory.eyecare,
        'screen time': RoadmapCategory.eyecare,
        'screen break': RoadmapCategory.eyecare,
        'blue light': RoadmapCategory.eyecare,
        'lower back': RoadmapCategory.ergonomics,
        'upper back': RoadmapCategory.ergonomics,
        'back pain': RoadmapCategory.ergonomics,
        'neck pain': RoadmapCategory.ergonomics,
        'tech neck': RoadmapCategory.ergonomics,
        'desk job': RoadmapCategory.ergonomics,
        'sitting all day': RoadmapCategory.ergonomics,
        'hair fall': RoadmapCategory.haircare,
        'hair loss': RoadmapCategory.haircare,
        'itchy scalp': RoadmapCategory.haircare,
        'drink water': RoadmapCategory.hydration,
        'more water': RoadmapCategory.hydration,
        'couch to 5k': RoadmapCategory.fitness,
        'home workout': RoadmapCategory.fitness,
        'deep work': RoadmapCategory.study,
        'exam prep': RoadmapCategory.study,
        'hostel food': RoadmapCategory.nutrition,
        'mess food': RoadmapCategory.nutrition,
        'balanced meals': RoadmapCategory.nutrition,
        'oily skin': RoadmapCategory.skincare,
        'acne prone': RoadmapCategory.skincare,
        'mental health': RoadmapCategory.mental,
        'panic attack': RoadmapCategory.mental,
        'daily walk': RoadmapCategory.wellness,
      };

  /// Single-token wellness synonyms mapped to their canonical [RoadmapCategory].
  static const Map<String, RoadmapCategory> _synonymToCategory =
      <String, RoadmapCategory>{
        // Sleep
        'sleep': RoadmapCategory.sleep,
        'insomnia': RoadmapCategory.sleep,
        '3am': RoadmapCategory.sleep,
        '2am': RoadmapCategory.sleep,
        '4am': RoadmapCategory.sleep,
        'sleepless': RoadmapCategory.sleep,
        'circadian': RoadmapCategory.sleep,
        'bedtime': RoadmapCategory.sleep,
        'nap': RoadmapCategory.sleep,
        'groggy': RoadmapCategory.sleep,
        'melatonin': RoadmapCategory.sleep,
        'awake': RoadmapCategory.sleep,
        'oversleep': RoadmapCategory.sleep,
        'restless': RoadmapCategory.sleep,
        'tired': RoadmapCategory.sleep,
        'fatigue': RoadmapCategory.sleep,

        // Skincare
        'pimple': RoadmapCategory.skincare,
        'pimples': RoadmapCategory.skincare,
        'acne': RoadmapCategory.skincare,
        'breakout': RoadmapCategory.skincare,
        'breakouts': RoadmapCategory.skincare,
        'blemish': RoadmapCategory.skincare,
        'skin': RoadmapCategory.skincare,
        'skincare': RoadmapCategory.skincare,
        'spf': RoadmapCategory.skincare,
        'sunscreen': RoadmapCategory.skincare,
        'cleanser': RoadmapCategory.skincare,
        'moisturizer': RoadmapCategory.skincare,
        'oily': RoadmapCategory.skincare,
        'blackhead': RoadmapCategory.skincare,
        'pores': RoadmapCategory.skincare,
        'face': RoadmapCategory.skincare,

        // Fitness
        'workout': RoadmapCategory.fitness,
        'gym': RoadmapCategory.fitness,
        'exercise': RoadmapCategory.fitness,
        'strength': RoadmapCategory.fitness,
        'bodyweight': RoadmapCategory.fitness,
        'pushup': RoadmapCategory.fitness,
        'squat': RoadmapCategory.fitness,
        'cardio': RoadmapCategory.fitness,
        'run': RoadmapCategory.fitness,
        'jog': RoadmapCategory.fitness,
        '5k': RoadmapCategory.fitness,
        'couch': RoadmapCategory.fitness,
        'marathon': RoadmapCategory.fitness,
        'stretch': RoadmapCategory.fitness,
        'mobility': RoadmapCategory.fitness,
        'flexibility': RoadmapCategory.fitness,
        'muscle': RoadmapCategory.fitness,
        'stamina': RoadmapCategory.fitness,
        'fitness': RoadmapCategory.fitness,
        'abs': RoadmapCategory.fitness,
        'core': RoadmapCategory.fitness,

        // Study
        'focus': RoadmapCategory.study,
        'exam': RoadmapCategory.study,
        'study': RoadmapCategory.study,
        'revision': RoadmapCategory.study,
        'memorize': RoadmapCategory.study,
        'procrastination': RoadmapCategory.study,
        'pomodoro': RoadmapCategory.study,
        'homework': RoadmapCategory.study,
        'assignment': RoadmapCategory.study,
        'concentration': RoadmapCategory.study,
        'distraction': RoadmapCategory.study,
        'semester': RoadmapCategory.study,
        'grades': RoadmapCategory.study,
        'syllabus': RoadmapCategory.study,

        // Ergonomics
        'neck': RoadmapCategory.ergonomics,
        'desk': RoadmapCategory.ergonomics,
        'posture': RoadmapCategory.ergonomics,
        'slouch': RoadmapCategory.ergonomics,
        'chair': RoadmapCategory.ergonomics,
        'spine': RoadmapCategory.ergonomics,
        'shoulder': RoadmapCategory.ergonomics,
        'ergonomic': RoadmapCategory.ergonomics,
        'ergonomics': RoadmapCategory.ergonomics,
        'wrist': RoadmapCategory.ergonomics,
        'sitting': RoadmapCategory.ergonomics,
        'laptop': RoadmapCategory.ergonomics,
        'stiff': RoadmapCategory.ergonomics,

        // Eyecare
        'eye': RoadmapCategory.eyecare,
        'eyes': RoadmapCategory.eyecare,
        'eyestrain': RoadmapCategory.eyecare,
        'screen': RoadmapCategory.eyecare,
        'blurry': RoadmapCategory.eyecare,
        'vision': RoadmapCategory.eyecare,
        'monitor': RoadmapCategory.eyecare,
        'blinking': RoadmapCategory.eyecare,
        'eyecare': RoadmapCategory.eyecare,

        // Haircare
        'hair': RoadmapCategory.haircare,
        'haircare': RoadmapCategory.haircare,
        'scalp': RoadmapCategory.haircare,
        'dandruff': RoadmapCategory.haircare,
        'shampoo': RoadmapCategory.haircare,
        'oiling': RoadmapCategory.haircare,
        'frizz': RoadmapCategory.haircare,

        // Hydration
        'water': RoadmapCategory.hydration,
        'hydrate': RoadmapCategory.hydration,
        'hydration': RoadmapCategory.hydration,
        'dehydrated': RoadmapCategory.hydration,
        'thirst': RoadmapCategory.hydration,
        'electrolyte': RoadmapCategory.hydration,
        'bottle': RoadmapCategory.hydration,
        'liters': RoadmapCategory.hydration,
        'fluid': RoadmapCategory.hydration,

        // Nutrition
        'nutrition': RoadmapCategory.nutrition,
        'diet': RoadmapCategory.nutrition,
        'meal': RoadmapCategory.nutrition,
        'hostel': RoadmapCategory.nutrition,
        'food': RoadmapCategory.nutrition,
        'eat': RoadmapCategory.nutrition,
        'protein': RoadmapCategory.nutrition,
        'breakfast': RoadmapCategory.nutrition,
        'lunch': RoadmapCategory.nutrition,
        'dinner': RoadmapCategory.nutrition,
        'junk': RoadmapCategory.nutrition,
        'cook': RoadmapCategory.nutrition,
        'mess': RoadmapCategory.nutrition,

        // Mental
        'stress': RoadmapCategory.mental,
        'anxiety': RoadmapCategory.mental,
        'anxious': RoadmapCategory.mental,
        'overwhelmed': RoadmapCategory.mental,
        'calm': RoadmapCategory.mental,
        'mindful': RoadmapCategory.mental,
        'mindfulness': RoadmapCategory.mental,
        'breath': RoadmapCategory.mental,
        'meditat': RoadmapCategory.mental,
        'journal': RoadmapCategory.mental,
        'burnout': RoadmapCategory.mental,
        'mood': RoadmapCategory.mental,
        'relax': RoadmapCategory.mental,
        'unwind': RoadmapCategory.mental,
        'mental': RoadmapCategory.mental,

        // General Wellness
        'walk': RoadmapCategory.wellness,
        'steps': RoadmapCategory.wellness,
        'wellness': RoadmapCategory.wellness,
        'habit': RoadmapCategory.wellness,
        'lifestyle': RoadmapCategory.wellness,
        'healthy': RoadmapCategory.wellness,
        'energy': RoadmapCategory.wellness,
      };

  /// Secondary category affinities so cross-tagged curated templates
  /// (e.g. `wellness` screen-break or daily walking templates) still get partial credit.
  static const Map<RoadmapCategory, Set<RoadmapCategory>> _relatedCategories =
      <RoadmapCategory, Set<RoadmapCategory>>{
        RoadmapCategory.eyecare: <RoadmapCategory>{RoadmapCategory.wellness},
        RoadmapCategory.fitness: <RoadmapCategory>{RoadmapCategory.wellness},
        RoadmapCategory.wellness: <RoadmapCategory>{
          RoadmapCategory.fitness,
          RoadmapCategory.mental,
        },
        RoadmapCategory.ergonomics: <RoadmapCategory>{RoadmapCategory.fitness},
        RoadmapCategory.sleep: <RoadmapCategory>{RoadmapCategory.mental},
      };

  /// Tokenizes and normalizes [prompt] into meaningful lowercase stems and phrases.
  static List<String> tokenize(String prompt) {
    final normalized = prompt
        .toLowerCase()
        .replaceAll("'", '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalized.isEmpty) return const <String>[];

    final tokens = <String>[];
    final seen = <String>{};

    // Preserve recognized multi-word phrases first.
    for (final phrase in _phraseToCategory.keys) {
      if (RegExp(r'\b' + RegExp.escape(phrase) + r'\b').hasMatch(normalized)) {
        if (seen.add(phrase)) {
          tokens.add(phrase);
        }
      }
    }

    for (final raw in normalized.split(' ')) {
      if (raw.isEmpty || _stopWords.contains(raw)) continue;
      final stemmed = _stem(raw);
      if (stemmed.isEmpty || _stopWords.contains(stemmed)) continue;
      if (seen.add(stemmed)) {
        tokens.add(stemmed);
      }
    }

    return tokens;
  }

  /// Returns the single highest-scoring curated [FallbackMatchResult], or `null`
  /// only when [templates] is empty.
  static FallbackMatchResult? match({
    required String prompt,
    required List<Roadmap> templates,
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    final ranked = matchAll(
      prompt: prompt,
      templates: templates,
      experienceLevel: experienceLevel,
      dailyAvailableMinutes: dailyAvailableMinutes,
      environment: environment,
    );
    return ranked.isEmpty ? null : ranked.first;
  }

  /// Scores and ranks every template in [templates] against [prompt] and optional
  /// user preference overrides, sorted highest confidence first.
  static List<FallbackMatchResult> matchAll({
    required String prompt,
    required List<Roadmap> templates,
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    if (templates.isEmpty) return const <FallbackMatchResult>[];

    final tokens = tokenize(prompt);
    final categoryVotes = <RoadmapCategory, int>{};
    final categoryMatchedTokens = <RoadmapCategory, List<String>>{};

    for (final token in tokens) {
      final mapped = _phraseToCategory[token] ?? _synonymToCategory[token];
      if (mapped != null) {
        final weight = token.contains(' ') ? 2 : 1;
        categoryVotes[mapped] = (categoryVotes[mapped] ?? 0) + weight;
        categoryMatchedTokens.putIfAbsent(mapped, () => <String>[]).add(token);
      }
    }

    RoadmapCategory? dominantCategory;
    var bestVotes = 0;
    for (final entry in categoryVotes.entries) {
      if (entry.value > bestVotes) {
        bestVotes = entry.value;
        dominantCategory = entry.key;
      }
    }

    final results = <FallbackMatchResult>[];
    for (final roadmap in templates) {
      final result = _scoreTemplate(
        roadmap: roadmap,
        tokens: tokens,
        categoryVotes: categoryVotes,
        categoryMatchedTokens: categoryMatchedTokens,
        dominantCategory: dominantCategory,
        experienceLevel: experienceLevel,
        dailyAvailableMinutes: dailyAvailableMinutes,
        environment: environment,
      );
      results.add(result);
    }

    results.sort((a, b) {
      final cmp = b.confidence.compareTo(a.confidence);
      if (cmp != 0) return cmp;
      // Deterministic tie-breaker: prefer general wellness template when
      // prompt had no recognizable intent, then sort by id.
      if (dominantCategory == null) {
        final aWellness = a.roadmap.categoryType == RoadmapCategory.wellness
            ? 1
            : 0;
        final bWellness = b.roadmap.categoryType == RoadmapCategory.wellness
            ? 1
            : 0;
        if (aWellness != bWellness) return bWellness.compareTo(aWellness);
      }
      return a.roadmap.id.compareTo(b.roadmap.id);
    });

    return results;
  }

  static FallbackMatchResult _scoreTemplate({
    required Roadmap roadmap,
    required List<String> tokens,
    required Map<RoadmapCategory, int> categoryVotes,
    required Map<RoadmapCategory, List<String>> categoryMatchedTokens,
    required RoadmapCategory? dominantCategory,
    String? experienceLevel,
    int? dailyAvailableMinutes,
    String? environment,
  }) {
    final signals = <String>{};
    final templateCategory = roadmap.categoryType;

    // 1. Category intent score (0.0 to 0.65).
    var categoryScore = 0.0;
    final directVotes = categoryVotes[templateCategory] ?? 0;
    if (directVotes > 0) {
      final isDominant = dominantCategory == templateCategory;
      final base = isDominant ? 0.44 : 0.24;
      final bonus = ((directVotes - 1) * 0.07).clamp(0.0, 0.21);
      categoryScore = base + bonus;
      signals.addAll(categoryMatchedTokens[templateCategory] ?? const []);
      signals.add('category:${roadmap.category}');
    } else if (dominantCategory != null &&
        (_relatedCategories[dominantCategory]?.contains(templateCategory) ??
            false)) {
      categoryScore = 0.18;
      signals.add('related:${roadmap.category}');
    }

    // 2. Direct lexical overlap against template title, description, audience & tasks (0.0 to 0.36).
    final titleTokens = _extractPlainTokens('${roadmap.title} ${roadmap.id}');
    final bodyTokens = _extractPlainTokens(
      <String>[
        roadmap.description,
        roadmap.targetAudience,
        for (final phase in roadmap.phases) ...<String>[
          phase.title,
          for (final task in phase.tasks) task.title,
        ],
      ].join(' '),
    );

    var lexicalHits = 0.0;
    for (final token in tokens) {
      final parts = token.split(' ');
      for (final part in parts) {
        if (part.length < 2) continue;
        if (titleTokens.contains(part)) {
          lexicalHits += 1.0;
          signals.add(part);
        } else if (bodyTokens.contains(part)) {
          lexicalHits += 0.45;
          signals.add(part);
        }
      }
    }
    final lexicalScore = (lexicalHits * 0.10).clamp(0.0, 0.25);

    // 3. Preference alignment tie-breaker (0.0 to 0.10), applied only when there
    // is already some intent/lexical relevance OR softly to break zero-signal ties.
    var prefScore = 0.0;
    final metadataText =
        '${roadmap.title} ${roadmap.description} ${roadmap.targetAudience}'
            .toLowerCase();

    if (experienceLevel != null && experienceLevel.trim().isNotEmpty) {
      final level = experienceLevel.trim().toLowerCase();
      if (metadataText.contains(level)) {
        prefScore += 0.035;
      }
    }

    if (environment != null && environment.trim().isNotEmpty) {
      final env = environment.trim().toLowerCase();
      if (env == 'home_no_equipment' &&
          (metadataText.contains('bodyweight') ||
              metadataText.contains('home') ||
              metadataText.contains('no equipment'))) {
        prefScore += 0.035;
      } else if (env == 'gym' && metadataText.contains('gym')) {
        prefScore += 0.035;
      } else if (env == 'home_basic_gear' &&
          (metadataText.contains('home') || metadataText.contains('basic'))) {
        prefScore += 0.025;
      }
    }

    if (dailyAvailableMinutes != null && dailyAvailableMinutes > 0) {
      final avgDuration = _averageTaskDuration(roadmap);
      if (avgDuration > 0 &&
          (avgDuration - dailyAvailableMinutes).abs() <= 10) {
        prefScore += 0.03;
      }
    }

    final hasSignal = categoryScore > 0 || lexicalScore > 0;
    final rawConfidence = hasSignal
        ? (categoryScore + lexicalScore + prefScore)
        : (0.05 + (prefScore * 0.5));
    final confidence = double.parse(
      rawConfidence.clamp(0.0, 1.0).toStringAsFixed(3),
    );

    return FallbackMatchResult(
      roadmap: roadmap,
      confidence: confidence,
      matchedSignals: List<String>.unmodifiable(signals),
      inferredCategory: dominantCategory,
    );
  }

  static Set<String> _extractPlainTokens(String text) {
    final cleaned = text
        .toLowerCase()
        .replaceAll("'", '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    final result = <String>{};
    for (final raw in cleaned.split(RegExp(r'\s+'))) {
      if (raw.length < 2 || _stopWords.contains(raw)) continue;
      result.add(_stem(raw));
      result.add(raw);
    }
    return result;
  }

  static double _averageTaskDuration(Roadmap roadmap) {
    var total = 0;
    var count = 0;
    for (final phase in roadmap.phases) {
      for (final task in phase.tasks) {
        if (task.durationMinutes > 0) {
          total += task.durationMinutes;
          count++;
        }
      }
    }
    return count == 0 ? 0 : total / count;
  }

  static String _stem(String word) {
    if (word.length <= 3) return word;
    if (word == 'pimples') return 'pimple';
    if (word == 'breakouts') return 'breakout';
    if (word == 'workouts') return 'workout';
    if (word == 'exams') return 'exam';
    if (word == 'meals') return 'meal';
    if (word == 'shoulders') return 'shoulder';
    if (word == 'running') return 'run';
    if (word == 'jogging') return 'jog';
    if (word == 'walking') return 'walk';
    if (word == 'stretching') return 'stretch';
    if (word == 'studying') return 'study';
    if (word == 'sleeping') return 'sleep';
    if (word == 'breathing') return 'breath';
    if (word == 'journaling') return 'journal';
    if (word == 'meditating' || word == 'meditation' || word == 'meditate') {
      return 'meditat';
    }
    if (word == 'hydrating' || word == 'hydrated') return 'hydrate';
    if (word == 'eating') return 'eat';
    if (word == 'cooking') return 'cook';
    if (word == 'slouching') return 'slouch';
    if (word == 'stressed') return 'stress';
    if (word == 'focusing' || word == 'focused') return 'focus';
    if (word.endsWith('ies') && word.length > 4) {
      return '${word.substring(0, word.length - 3)}y';
    }
    if (word.endsWith('s') && !word.endsWith('ss') && word.length > 4) {
      return word.substring(0, word.length - 1);
    }
    return word;
  }
}
