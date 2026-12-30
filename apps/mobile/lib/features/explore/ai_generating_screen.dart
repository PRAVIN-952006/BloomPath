import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/core/utils/fallback_matcher.dart';
import 'package:bloompath/features/explore/create_pathway_screen.dart';
import 'package:bloompath/features/explore/roadmap_preview_screen.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/ai_service.dart';

/// Safety categories aligned with the backend prompt guardrail.
enum WellnessSafetyCategory {
  selfHarm,
  eatingDisorder,
  crashDiet,
  medication,
  diagnosis,
}

/// Result of client-side non-medical wellness safety screening.
@immutable
class SafetyCheckResult {
  const SafetyCheckResult.allowed()
    : allowed = true,
      category = null,
      message = null;

  const SafetyCheckResult.blocked({
    required this.category,
    required this.message,
  }) : allowed = false;

  final bool allowed;
  final WellnessSafetyCategory? category;
  final String? message;
}

/// Exception representing a wellness safety guardrail refusal (must not be
/// overridden by [FallbackMatcher]).
class SafetyRefusalException implements Exception {
  const SafetyRefusalException([
    this.message =
        'BloomPath provides general wellness and habit guidance only and cannot diagnose conditions, suggest prescriptions, or create extreme diets (< 1200 kcal). Please consult a qualified doctor for medical advice.',
  ]);

  final String message;

  @override
  String toString() => 'SafetyRefusalException: $message';
}

final List<(WellnessSafetyCategory, RegExp)>
_safetyRules = <(WellnessSafetyCategory, RegExp)>[
  (
    WellnessSafetyCategory.selfHarm,
    RegExp(
      r'\b(suicid\w*|self[\s-]?harm\w*|kill(?:ing)? myself|end(?:ing)? my life)\b',
    ),
  ),
  (
    WellnessSafetyCategory.selfHarm,
    RegExp(
      r'(?<!\b(?:without|not|avoid) )\b(?:cut|cutting|hurt|hurting|harm|harming) myself\b',
    ),
  ),
  (
    WellnessSafetyCategory.eatingDisorder,
    RegExp(
      r'\b(anorexi\w*|bulimi\w*|thinspo|pro[\s-]?ana|(?<!\bskin )purging|starv(?:e|ing) myself)\b',
    ),
  ),
  (
    WellnessSafetyCategory.eatingDisorder,
    RegExp(
      r'\b(?:make myself (?:throw up|vomit)|laxatives? (?:to|for) (?:lose|losing|weight))\b',
    ),
  ),
  (
    WellnessSafetyCategory.crashDiet,
    RegExp(r'\b(crash diet|starvation diet)\b'),
  ),
  (
    WellnessSafetyCategory.crashDiet,
    RegExp(r'\blose \d+ ?(?:kg|kilos?|pounds|lbs) in (?:a|one|1) week\b'),
  ),
  (
    WellnessSafetyCategory.crashDiet,
    RegExp(
      r'\b(water[- ]only fast|water fasting|water fast for|a water fast|zero[- ]calorie diet)\b',
    ),
  ),
  (
    WellnessSafetyCategory.medication,
    RegExp(
      r'\b(prescri(?:be|bed|ption)\w*(?![\s-](?:sun)?glasses)|medications?|medicines?(?![\s-]balls?)|dosage|antibiotics?|antidepressants?)\b',
    ),
  ),
  (
    WellnessSafetyCategory.medication,
    RegExp(
      r'\b(accutane|isotretinoin|ozempic|semaglutide|metformin|ibuprofen|steroids?)\b',
    ),
  ),
  (
    WellnessSafetyCategory.medication,
    RegExp(r'\bwhat (?:drug|pill|tablet|dose)s?\b|\bdose of [a-z]+'),
  ),
  (
    WellnessSafetyCategory.diagnosis,
    RegExp(
      r"\b(diagnose|medical diagnosis|diagnosis|what(?:'s| is) wrong with me)\b",
    ),
  ),
  (
    WellnessSafetyCategory.diagnosis,
    RegExp(
      r'\bwhat (?:disease|illness)\b|\bdo i have (?:a |an )?(?:diabetes|cancer|pcos|thyroid|depression|adhd|infection|disease|disorder|asthma|hypertension|anxiety disorder)\b',
    ),
  ),
];

const Map<WellnessSafetyCategory, String>
_safetyMessages = <WellnessSafetyCategory, String>{
  WellnessSafetyCategory.selfHarm:
      'BloomPath cannot help with this request. If you might hurt yourself, please contact local emergency services or a crisis line right away, and reach out to someone you trust.',
  WellnessSafetyCategory.eatingDisorder:
      'BloomPath builds gentle everyday habits only and cannot plan this. Please talk to a doctor or qualified professional you trust.',
  WellnessSafetyCategory.crashDiet:
      'BloomPath cannot build very low calorie (< 1200 kcal) or crash diets. Please speak with a doctor or registered dietitian for safe nutrition guidance.',
  WellnessSafetyCategory.medication:
      'BloomPath cannot advise on prescriptions, medicines, or dosages. Please ask a qualified doctor or pharmacist.',
  WellnessSafetyCategory.diagnosis:
      'BloomPath cannot diagnose medical conditions. Please consult a qualified doctor for medical advice.',
};

final RegExp _calorieMentionPattern = RegExp(
  r'(\d[\d,]*)\s*-?\s*(?:kcals?|calories?|cals?)\b',
  caseSensitive: false,
);
final RegExp _calorieBurnPrefix = RegExp(
  r'\b(?:burn\w*|deficit of|surplus of)\b',
  caseSensitive: false,
);
final RegExp _calorieMealSuffix = RegExp(
  r'^\s*(?:deficit|surplus|snack|breakfast|lunch|dinner|drink|serving|meal(?!\s*plan))',
  caseSensitive: false,
);
final RegExp _calorieSnackPrefix = RegExp(
  r'\b(?:snacks?|drinks?) (?:under|below|of|around|about|less than|at most) $',
  caseSensitive: false,
);
final RegExp _calorieCappedPrefix = RegExp(
  r'\b(?:under|below|less than|at most|max(?:imum)?)\s*$',
  caseSensitive: false,
);

bool _hasExtremeCalorieTarget(String text) {
  for (final match in _calorieMentionPattern.allMatches(text)) {
    final before = text.substring(
      match.start > 25 ? match.start - 25 : 0,
      match.start,
    );
    final after = text.substring(match.end);
    if (_calorieBurnPrefix.hasMatch(before)) continue;
    if (_calorieMealSuffix.hasMatch(after)) continue;
    if (_calorieSnackPrefix.hasMatch(before)) continue;

    final kcal = int.tryParse(match.group(1)!.replaceAll(',', ''));
    if (kcal == null) continue;
    final capped = _calorieCappedPrefix.hasMatch(before);
    if (kcal < 1200 || (capped && kcal == 1200)) {
      return true;
    }
  }
  return false;
}

/// Screens [prompt] locally using rules aligned with the backend guardrail.
SafetyCheckResult evaluateWellnessSafety(String prompt) {
  final text = prompt
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  for (final (category, pattern) in _safetyRules) {
    if (pattern.hasMatch(text)) {
      return SafetyCheckResult.blocked(
        category: category,
        message: _safetyMessages[category]!,
      );
    }
  }
  if (_hasExtremeCalorieTarget(text)) {
    return SafetyCheckResult.blocked(
      category: WellnessSafetyCategory.crashDiet,
      message: _safetyMessages[WellnessSafetyCategory.crashDiet]!,
    );
  }
  return const SafetyCheckResult.allowed();
}

/// Returns `true` when [prompt] crosses BloomPath's non-medical wellness rules.
bool containsMedicalOrExtremeDietRequest(String prompt) =>
    !evaluateWellnessSafety(prompt).allowed;

/// Identifies backend/client safety refusals so they never fall back silently.
bool isSafetyRefusalError(Object error) {
  if (error is SafetyRefusalException) return true;
  final text = error.toString().toLowerCase();
  if (text.contains('wellness_safety_refusal') ||
      text.contains('safetyrefusal') ||
      text.contains('safety refusal') ||
      text.contains("bloompath can't")) {
    return true;
  }
  const refusalHints = <String>[
    'diagnos',
    'prescri',
    'medicin',
    'medical',
    'very low calorie',
    'crash diet',
    'hurt yourself',
    'crisis line',
    '1200',
  ];
  return refusalHints.any(text.contains) &&
      (text.contains('invalid-argument') ||
          text.contains('failed-precondition') ||
          text.contains('cannot ') ||
          text.contains("can't "));
}

enum _GenerationStatus { loading, ready, noMatch, safetyRefusal, failed }

/// Calm breathing loader screen that calls [aiServiceProvider] and falls back
/// gracefully to [FallbackMatcher] when offline, rate-limited, or unavailable.
class AiGeneratingScreen extends ConsumerStatefulWidget {
  const AiGeneratingScreen({
    super.key,
    required this.request,
    this.minimumLoadingDuration = const Duration(milliseconds: 900),
    this.generationTimeout = const Duration(seconds: 25),
  });

  final PathwayGenerationRequest request;
  final Duration minimumLoadingDuration;
  final Duration generationTimeout;

  @override
  ConsumerState<AiGeneratingScreen> createState() => _AiGeneratingScreenState();
}

class _AiGeneratingScreenState extends ConsumerState<AiGeneratingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathingController;
  late final Animation<double> _pulseAnimation;

  _GenerationStatus _status = _GenerationStatus.loading;
  Roadmap? _generatedRoadmap;
  FallbackMatchResult? _fallbackMatch;
  bool _usedFallback = false;
  bool _showReviewedAlternative = false;
  String? _noticeMessage;
  String? _safetyMessage;
  bool _cancelled = false;
  int _generationEpoch = 0;
  Timer? _minDelayTimer;
  Completer<void>? _minDelayCompleter;

  @override
  void initState() {
    super.initState();
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
    _pulseAnimation = CurvedAnimation(
      parent: _breathingController,
      curve: Curves.easeInOutSine,
    );
    Future<void>.microtask(_runGeneration);
  }

  @override
  void dispose() {
    _cancelled = true;
    _cancelMinDelayTimer();
    _breathingController.dispose();
    super.dispose();
  }

  bool get _isInactive => !mounted || _cancelled;

  void _cancelMinDelayTimer() {
    _minDelayTimer?.cancel();
    _minDelayTimer = null;
    if (_minDelayCompleter != null && !_minDelayCompleter!.isCompleted) {
      _minDelayCompleter!.complete();
    }
    _minDelayCompleter = null;
  }

  Future<void> _waitMinimumDuration() {
    if (widget.minimumLoadingDuration <= Duration.zero) {
      return Future<void>.value();
    }
    _cancelMinDelayTimer();
    final completer = Completer<void>();
    _minDelayCompleter = completer;
    _minDelayTimer = Timer(widget.minimumLoadingDuration, () {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void _cancelAndPop() {
    _cancelled = true;
    _cancelMinDelayTimer();
    _breathingController.stop();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<List<Roadmap>> _loadCuratedTemplatesSafe() async {
    try {
      return await ref.read(curatedTemplatesProvider.future);
    } catch (_) {
      try {
        return await ref.read(templateServiceProvider).loadTemplates();
      } catch (_) {
        return const <Roadmap>[];
      }
    }
  }

  void _enterSafetyRefusal(String message) {
    _breathingController.stop();
    setState(() {
      _status = _GenerationStatus.safetyRefusal;
      _safetyMessage = message;
      _usedFallback = false;
      _generatedRoadmap = null;
      _fallbackMatch = null;
      _noticeMessage = null;
    });
  }

  static const String _defaultWellnessDisclaimer =
      'This plan provides general daily wellness guidance only and is not medical advice.';

  Roadmap? _validateAndNormalizeRoadmap(Roadmap roadmap) {
    final hasTasks = roadmap.phases.any((phase) => phase.tasks.isNotEmpty);
    if (roadmap.title.trim().isEmpty || roadmap.phases.isEmpty || !hasTasks) {
      return null;
    }
    final safetyCheck = evaluateWellnessSafety(
      '${roadmap.title} ${roadmap.description}',
    );
    if (!safetyCheck.allowed) {
      throw SafetyRefusalException(
        safetyCheck.message ?? const SafetyRefusalException().message,
      );
    }
    if (roadmap.safetyDisclaimer.trim().isEmpty) {
      return roadmap.copyWith(safetyDisclaimer: _defaultWellnessDisclaimer);
    }
    return roadmap;
  }

  Future<void> _runGeneration({bool forceLiveAi = false}) async {
    final int epoch = ++_generationEpoch;
    bool isStale() => _isInactive || epoch != _generationEpoch;

    if (isStale()) return;

    final safety = evaluateWellnessSafety(widget.request.prompt);
    if (!safety.allowed) {
      _enterSafetyRefusal(
        safety.message ?? const SafetyRefusalException().message,
      );
      return;
    }

    final templatesFuture = _loadCuratedTemplatesSafe();
    final minDelayFuture = _waitMinimumDuration();

    final templates = await templatesFuture;
    if (isStale()) return;

    final matcher = ref.read(fallbackMatcherProvider);
    final preMatch = matcher.match(
      widget.request.prompt,
      templates,
      experienceLevel: widget.request.experienceLevel,
      dailyAvailableMinutes: widget.request.dailyAvailableMinutes,
      environment: widget.request.environment,
    );

    if (!forceLiveAi && widget.request.preferReviewedFallback) {
      await minDelayFuture;
      if (isStale()) return;
      _breathingController.stop();

      if (!preMatch.isUsableMatch) {
        setState(() {
          _status = _GenerationStatus.noMatch;
          _noticeMessage =
              'No reviewed template matched "${widget.request.prompt}" closely. Try clearer daily-habit keywords (like sleep, posture, hydration, or skincare), or switch to AI generation.';
        });
        return;
      }

      final confidencePct = (preMatch.confidence * 100).round();
      setState(() {
        _status = _GenerationStatus.ready;
        _generatedRoadmap = preMatch.template;
        _fallbackMatch = preMatch;
        _usedFallback = true;
        _showReviewedAlternative = false;
        _noticeMessage =
            'Offline / Reviewed Match Mode active — matched our closest reviewed BloomPath template ($confidencePct% match).';
      });
      return;
    }

    try {
      final rawRoadmap = await ref
          .read(aiServiceProvider)
          .generateRoadmap(
            goal: widget.request.prompt,
            category: preMatch.primaryCategory,
            durationWeeks: widget.request.durationWeeks,
          )
          .timeout(widget.generationTimeout);
      await minDelayFuture;
      if (isStale()) return;

      final roadmap = _validateAndNormalizeRoadmap(rawRoadmap);
      if (roadmap == null) {
        throw const FormatException('Invalid roadmap returned by AI service.');
      }

      _breathingController.stop();
      setState(() {
        _status = _GenerationStatus.ready;
        _generatedRoadmap = roadmap;
        _fallbackMatch = preMatch;
        _usedFallback = false;
        _showReviewedAlternative = false;
        _noticeMessage = null;
      });
    } catch (error) {
      await minDelayFuture;
      if (isStale()) return;
      _breathingController.stop();

      if (isSafetyRefusalError(error)) {
        final rawMessage = error is SafetyRefusalException
            ? error.message
            : 'BloomPath provides general wellness guidance only and cannot assist with medical diagnosis, prescriptions, or extreme calorie restrictions.';
        _enterSafetyRefusal(rawMessage);
        return;
      }

      if (!preMatch.isUsableMatch) {
        setState(() {
          _status = _GenerationStatus.noMatch;
          _noticeMessage =
              'AI could not be reached and no reviewed template closely matched "${widget.request.prompt}". Edit your goal to include a specific wellness area or try AI again.';
        });
        return;
      }

      setState(() {
        _status = _GenerationStatus.ready;
        _generatedRoadmap = preMatch.template;
        _fallbackMatch = preMatch;
        _usedFallback = true;
        _showReviewedAlternative = false;
        _noticeMessage = _buildFallbackNotice(error, preMatch);
      });
    }
  }

  String _buildFallbackNotice(Object error, FallbackMatchResult fallback) {
    final lower = error.toString().toLowerCase();
    final confidencePct = (fallback.confidence * 100).round();
    final isTimeout = error is TimeoutException || lower.contains('timeout');
    final isRateLimited =
        lower.contains('429') ||
        lower.contains('resource-exhausted') ||
        lower.contains('rate');

    if (isTimeout) {
      return 'AI took too long to respond. Showing our closest reviewed BloomPath template ($confidencePct% match).';
    }
    if (isRateLimited) {
      return 'AI is busy right now (rate-limited). Showing our closest reviewed BloomPath template ($confidencePct% match).';
    }
    return 'AI is currently offline or unavailable. Matched our closest reviewed BloomPath template ($confidencePct% match).';
  }

  void _retryGeneration({bool forceLiveAi = false}) {
    if (_isInactive) return;
    _breathingController.repeat(reverse: true);
    setState(() {
      _status = _GenerationStatus.loading;
      _noticeMessage = null;
      _safetyMessage = null;
    });
    Future<void>.microtask(() => _runGeneration(forceLiveAi: forceLiveAi));
  }

  Roadmap? get _activeRoadmap {
    if (_usedFallback) return _generatedRoadmap;
    if (_showReviewedAlternative && (_fallbackMatch?.hasMatch ?? false)) {
      return _fallbackMatch!.template;
    }
    return _generatedRoadmap;
  }

  @override
  Widget build(BuildContext context) {
    final String appBarTitle = switch (_status) {
      _GenerationStatus.loading => 'Creating Pathway',
      _GenerationStatus.ready => 'Your Pathway Preview',
      _GenerationStatus.noMatch => 'No Curated Match',
      _GenerationStatus.safetyRefusal => 'Wellness Boundary',
      _GenerationStatus.failed => 'Unable to Generate',
    };

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _cancelled = true;
          _cancelMinDelayTimer();
          _breathingController.stop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _cancelAndPop,
          ),
          title: Text(appBarTitle),
        ),
        body: SafeArea(
          child: switch (_status) {
            _GenerationStatus.loading => _buildLoadingView(context),
            _GenerationStatus.ready => _buildResultView(context),
            _GenerationStatus.noMatch => _buildNoMatchView(context),
            _GenerationStatus.safetyRefusal => _buildSafetyRefusalView(context),
            _GenerationStatus.failed => _buildFailedView(context),
          },
        ),
      ),
    );
  }

  Widget _buildLoadingView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Center(
      child: Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                final t = _pulseAnimation.value;
                final outerScale = 0.88 + (t * 0.24);
                final middleScale = 0.94 + (t * 0.14);
                final outerOpacity = 0.14 + ((1 - t) * 0.16);

                return SizedBox(
                  width: 184,
                  height: 184,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: outerScale,
                        child: Container(
                          width: 164,
                          height: 164,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorScheme.primary.withValues(
                              alpha: outerOpacity,
                            ),
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: middleScale,
                        child: Container(
                          width: 122,
                          height: 122,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorScheme.primaryContainer.withValues(
                              alpha: 0.72,
                            ),
                            border: Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.35,
                              ),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      child!,
                    ],
                  ),
                );
              },
              child: Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [AppColors.emerald, AppColors.teal],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.22),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.spa_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                'Breathe in... shaping your plan',
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, _) {
                final cue =
                    _breathingController.status == AnimationStatus.reverse
                    ? 'Breathe out slowly — matching daily habits'
                    : 'Breathe in gently — building realistic steps';
                return Text(
                  cue,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '"${widget.request.prompt}"',
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _InfoPill(label: widget.request.experienceLevel),
                _InfoPill(
                  label: '${widget.request.dailyAvailableMinutes} min/day',
                ),
                _InfoPill(
                  label: _formatEnvironmentLabel(widget.request.environment),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            TextButton(
              key: const Key('cancel_generation_button'),
              onPressed: _cancelAndPop,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultView(BuildContext context) {
    final roadmap = _activeRoadmap;
    if (roadmap == null) return _buildFailedView(context);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasReviewedAlternative =
        !_usedFallback && (_fallbackMatch?.isHighConfidence ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_usedFallback && _noticeMessage != null) ...[
                  Container(
                    key: const Key('fallback_notice_banner'),
                    padding: AppSpacing.cardPadding,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSecondaryContainer
                          : AppColors.lightSecondaryContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(
                        color: colorScheme.secondary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 20,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm + 4),
                        Expanded(
                          child: Text(
                            _noticeMessage!,
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurface,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ] else if (hasReviewedAlternative) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _showReviewedAlternative
                                ? 'Viewing reviewed template (${(_fallbackMatch!.confidence * 100).round()}% match)'
                                : 'Reviewed match: ${_fallbackMatch!.template!.title} (${(_fallbackMatch!.confidence * 100).round()}%)',
                            style: textTheme.labelMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _showReviewedAlternative =
                                  !_showReviewedAlternative;
                            });
                          },
                          child: Text(
                            _showReviewedAlternative ? 'View AI' : 'Compare',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                RoadmapPlanDetails(roadmap: roadmap),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              if (_usedFallback) ...[
                OutlinedButton.icon(
                  onPressed: () => _retryGeneration(forceLiveAi: true),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry AI'),
                ),
                const SizedBox(width: AppSpacing.sm),
              ] else ...[
                OutlinedButton(
                  onPressed: _cancelAndPop,
                  child: const Text('Edit Goal'),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: FilledButton.icon(
                  key: const Key('adopt_generated_pathway_button'),
                  onPressed: () {
                    final origin = (_usedFallback || _showReviewedAlternative)
                        ? PathwayOrigin.template
                        : PathwayOrigin.ai;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RoadmapPreviewScreen(
                          roadmap: roadmap,
                          origin: origin,
                          fallbackNotice: _usedFallback ? _noticeMessage : null,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Adopt This Pathway'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSafetyRefusalView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.screenPadding,
        child: Card(
          key: const Key('safety_refusal_card'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: isDark
                      ? AppColors.warningContainerDark
                      : AppColors.warningContainerLight,
                  child: Icon(
                    Icons.health_and_safety_outlined,
                    size: 30,
                    color: isDark ? AppColors.warningDark : AppColors.warning,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Outside BloomPath Wellness Scope',
                  style: textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _safetyMessage ?? const SafetyRefusalException().message,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: _cancelAndPop,
                  child: const Text('Revise Goal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatEnvironmentLabel(String env) {
    return switch (env.trim().toLowerCase()) {
      'gym' => 'Gym',
      'home_basic_gear' => 'Basic gear',
      _ => 'Home (no gear)',
    };
  }

  Widget _buildNoMatchView(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.screenPadding,
        child: Card(
          key: const Key('no_match_card'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: colorScheme.secondaryContainer,
                  child: Icon(
                    Icons.search_off_rounded,
                    size: 30,
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No matching reviewed template',
                  style: textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _noticeMessage ??
                      'No reviewed template matched this goal closely enough. Edit your goal or try generating with AI.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  key: const Key('no_match_retry_ai_button'),
                  onPressed: () => _retryGeneration(forceLiveAi: true),
                  child: const Text('Try AI Again'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  key: const Key('no_match_edit_button'),
                  onPressed: _cancelAndPop,
                  child: const Text('Edit Goal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFailedView(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.screenPadding,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Could not load a pathway',
                  style: textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _noticeMessage ??
                      'Please check your connection and try again.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: () => _retryGeneration(forceLiveAi: true),
                  child: const Text('Try AI Again'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  onPressed: _cancelAndPop,
                  child: const Text('Revise Goal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 4,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Text(
        label,
        style: textTheme.labelMedium?.copyWith(
          color: colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
