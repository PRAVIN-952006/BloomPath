import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/core/utils/fallback_matcher.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/ai_service.dart';

/// Exception indicating that an AI request was refused for wellness safety
/// boundaries (e.g., medical diagnosis, prescriptions, or unsafe diets).
///
/// Safety refusals must be communicated clearly to the user and must never be
/// silently overridden by [FallbackMatcher].
class AISafetyRefusalException implements Exception {
  const AISafetyRefusalException([
    this.message =
        'BloomPath focuses on everyday wellness habits and cannot provide '
        'medical diagnoses, prescriptions, or extreme diet plans. Please '
        'consult a qualified healthcare professional for medical guidance.',
  ]);

  final String message;

  @override
  String toString() => 'AISafetyRefusalException: $message';
}

/// Checks whether [error] represents a wellness/medical safety refusal rather
/// than a transient connectivity, rate-limit, or availability failure.
bool isSafetyRefusalError(Object error) {
  if (error is AISafetyRefusalException) return true;
  final text = error.toString().toLowerCase();
  const refusalMarkers = <String>[
    'safety_refusal',
    'safety refusal',
    'medical diagnosis',
    'medical advice',
    'medical treatment',
    'prescription',
    'extreme diet',
    '1200 kcal',
    'self-harm',
    'self harm',
    'content policy',
    'refused for safety',
  ];
  return refusalMarkers.any(text.contains);
}

enum _GenerationPhase { loading, success, fallback, safetyRefusal, error }

/// Calm animated loading screen that invokes [aiServiceProvider], handles
/// safety refusals without fallback override, falls back gracefully to
/// [FallbackMatcher] on offline/429/unavailable failures, and previews the
/// resulting [Roadmap].
class AiGeneratingScreen extends ConsumerStatefulWidget {
  const AiGeneratingScreen({
    super.key,
    required this.prompt,
    this.experienceLevel = 'beginner',
    this.dailyAvailableMinutes = 20,
    this.environment = 'home_no_equipment',
    this.minimumLoadingDuration = const Duration(milliseconds: 900),
  });

  final String prompt;
  final String experienceLevel;
  final int dailyAvailableMinutes;
  final String environment;

  /// Minimum time the breathing loader stays visible so transitions feel calm.
  final Duration minimumLoadingDuration;

  @override
  ConsumerState<AiGeneratingScreen> createState() => _AiGeneratingScreenState();
}

class _AiGeneratingScreenState extends ConsumerState<AiGeneratingScreen>
    with SingleTickerProviderStateMixin {
  static const List<String> _loadingPhrases = <String>[
    'Understanding your goal...',
    'Tailoring small daily steps...',
    'Checking wellness safety guidelines...',
    'Preparing your pathway...',
  ];

  late final AnimationController _breathingController;
  late final Animation<double> _breathingCurve;
  Timer? _phraseTimer;

  bool _isDisposed = false;
  int _phraseIndex = 0;
  int _attemptNonce = 0;

  _GenerationPhase _phase = _GenerationPhase.loading;
  Roadmap? _roadmap;
  FallbackMatchResult? _fallbackMatch;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
    _breathingCurve = CurvedAnimation(
      parent: _breathingController,
      curve: Curves.easeInOutSine,
    );
    _startPhraseCycle();
    _runGeneration();
  }

  void _startPhraseCycle() {
    _phraseTimer?.cancel();
    _phraseTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (_isDisposed || !mounted || _phase != _GenerationPhase.loading) {
        return;
      }
      setState(() {
        _phraseIndex = (_phraseIndex + 1) % _loadingPhrases.length;
      });
    });
  }

  void _stopLoaderAnimations() {
    _phraseTimer?.cancel();
    _phraseTimer = null;
    if (_breathingController.isAnimating) {
      _breathingController.stop();
    }
  }

  Future<void> _runGeneration() async {
    final currentAttempt = ++_attemptNonce;

    if (!_isDisposed && mounted && _phase != _GenerationPhase.loading) {
      setState(() {
        _phase = _GenerationPhase.loading;
        _phraseIndex = 0;
        _statusMessage = null;
      });
      if (!_breathingController.isAnimating) {
        _breathingController.repeat(reverse: true);
      }
      _startPhraseCycle();
    }

    final templates = await _loadCuratedTemplatesSafely();
    if (_isDisposed || !mounted || currentAttempt != _attemptNonce) return;

    final matchedTemplate = FallbackMatcher.match(
      prompt: widget.prompt,
      templates: templates,
      experienceLevel: widget.experienceLevel,
      dailyAvailableMinutes: widget.dailyAvailableMinutes,
      environment: widget.environment,
    );

    final delayFuture = widget.minimumLoadingDuration > Duration.zero
        ? Future<void>.delayed(widget.minimumLoadingDuration)
        : Future<void>.value();

    try {
      final aiService = ref.read(aiServiceProvider);
      final generated = await aiService.generateRoadmap(
        goal: widget.prompt,
        category: matchedTemplate?.inferredCategory?.name,
        durationWeeks: 2,
      );
      await delayFuture;

      if (_isDisposed || !mounted || currentAttempt != _attemptNonce) return;

      _stopLoaderAnimations();
      setState(() {
        _phase = _GenerationPhase.success;
        _roadmap = generated;
        _fallbackMatch = matchedTemplate;
        _statusMessage = null;
      });
    } catch (error) {
      if (isSafetyRefusalError(error)) {
        if (_isDisposed || !mounted || currentAttempt != _attemptNonce) return;
        _stopLoaderAnimations();
        final refusalText = error is AISafetyRefusalException
            ? error.message
            : 'BloomPath provides general wellness habit plans and cannot '
                  'offer medical diagnoses, prescriptions, or unsafe diet '
                  'plans. Please speak with a qualified healthcare professional '
                  'for medical advice.';
        setState(() {
          _phase = _GenerationPhase.safetyRefusal;
          _roadmap = null;
          _fallbackMatch = null;
          _statusMessage = refusalText;
        });
        return;
      }

      if (_isDisposed || !mounted || currentAttempt != _attemptNonce) return;
      _stopLoaderAnimations();

      if (matchedTemplate != null) {
        setState(() {
          _phase = _GenerationPhase.fallback;
          _roadmap = matchedTemplate.roadmap;
          _fallbackMatch = matchedTemplate;
          _statusMessage = _buildFallbackNotice(error, matchedTemplate);
        });
      } else {
        setState(() {
          _phase = _GenerationPhase.error;
          _roadmap = null;
          _fallbackMatch = null;
          _statusMessage =
              'We could not generate a pathway right now and no offline '
              'templates were available. Please try again.';
        });
      }
    }
  }

  Future<List<Roadmap>> _loadCuratedTemplatesSafely() async {
    try {
      return await ref.read(curatedTemplatesProvider.future);
    } catch (_) {
      return const <Roadmap>[];
    }
  }

  String _buildFallbackNotice(Object error, FallbackMatchResult match) {
    final lower = error.toString().toLowerCase();
    final reason =
        (lower.contains('429') ||
            lower.contains('rate') ||
            lower.contains('quota') ||
            lower.contains('resource-exhausted'))
        ? 'AI generation is temporarily rate-limited'
        : (lower.contains('offline') ||
              lower.contains('socket') ||
              lower.contains('network') ||
              lower.contains('unavailable'))
        ? 'AI generation is currently offline'
        : 'AI generation is temporarily unavailable';
    final percent = (match.confidence * 100).round();
    if (match.isHighConfidence) {
      return '$reason — matched a reviewed pathway ($percent% match).';
    }
    return '$reason — showing the closest reviewed starter pathway.';
  }

  @override
  void dispose() {
    _isDisposed = true;
    _phraseTimer?.cancel();
    _phraseTimer = null;
    _breathingController.stop();
    _breathingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_phase) {
      _GenerationPhase.loading => 'Crafting Your Pathway',
      _GenerationPhase.success => 'Your Custom Pathway',
      _GenerationPhase.fallback => 'Matched Curated Pathway',
      _GenerationPhase.safetyRefusal => 'Wellness Safety Notice',
      _GenerationPhase.error => 'Generation Unavailable',
    };

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: switch (_phase) {
          _GenerationPhase.loading => _buildLoadingView(context),
          _GenerationPhase.success => _buildResultView(
            context,
            roadmap: _roadmap!,
            isFallback: false,
          ),
          _GenerationPhase.fallback => _buildResultView(
            context,
            roadmap: _roadmap!,
            isFallback: true,
          ),
          _GenerationPhase.safetyRefusal => _buildSafetyRefusalView(context),
          _GenerationPhase.error => _buildErrorView(context),
        },
      ),
    );
  }

  Widget _buildLoadingView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _breathingCurve,
              builder: (context, child) {
                final t = _breathingCurve.value;
                final outerScale = 0.88 + (0.22 * t);
                final middleScale = 0.92 + (0.14 * t);
                final outerOpacity = 0.14 + (0.14 * (1 - t));
                final middleOpacity = 0.22 + (0.16 * t);

                return SizedBox(
                  width: 196,
                  height: 196,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: outerScale,
                        child: Container(
                          width: 176,
                          height: 176,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.teal.withValues(
                              alpha: outerOpacity,
                            ),
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: middleScale,
                        child: Container(
                          width: 132,
                          height: 132,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.emerald.withValues(
                                alpha: middleOpacity + 0.25,
                              ),
                              width: 2.5,
                            ),
                            color: AppColors.emerald.withValues(
                              alpha: middleOpacity,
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
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [AppColors.emerald, AppColors.teal],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: Colors.white,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              _loadingPhrases[_phraseIndex],
              key: const Key('ai_loading_phrase'),
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Take a slow breath while we shape a realistic routine around your goal.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              width: double.infinity,
              padding: AppSpacing.cardPadding,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Text(
                '"${widget.prompt}"',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultView(
    BuildContext context, {
    required Roadmap roadmap,
    required bool isFallback,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final highConfidenceCurated =
        !isFallback &&
        _fallbackMatch != null &&
        _fallbackMatch!.isHighConfidence;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isFallback && _statusMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Container(
              key: const Key('fallback_notice_banner'),
              padding: AppSpacing.cardPadding,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.warningContainerDark
                    : AppColors.warningContainerLight,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: (isDark ? AppColors.warningDark : AppColors.warning)
                      .withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.offline_bolt_outlined,
                    size: 20,
                    color: isDark ? AppColors.warningDark : AppColors.warning,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _statusMessage!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TextButton.icon(
                          key: const Key('retry_ai_button'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _runGeneration,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Try AI again'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (highConfidenceCurated)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Container(
              key: const Key('curated_match_banner'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm + 2,
              ),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.35),
                ),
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
                      'Reviewed template match: ${_fallbackMatch!.roadmap.title}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('preview_curated_match_button'),
                    onPressed: () => showTemplateDetailSheet(
                      context,
                      _fallbackMatch!.roadmap,
                    ),
                    child: const Text('View'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: TemplateDetailSheet(roadmap: roadmap),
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
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const Key('safety_refusal_card'),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.warningContainerDark
                    : AppColors.warningContainerLight,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                border: Border.all(
                  color: (isDark ? AppColors.warningDark : AppColors.warning)
                      .withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.health_and_safety_outlined,
                    size: 44,
                    color: isDark ? AppColors.warningDark : AppColors.warning,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'We cannot generate a plan for this request',
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _statusMessage ??
                        'BloomPath supports everyday wellness habits only and '
                            'cannot provide medical diagnosis or treatment.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              key: const Key('revise_goal_button'),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Revise My Goal'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Unable to load a pathway',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _statusMessage ?? 'Please check your connection and try again.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: _runGeneration,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}
