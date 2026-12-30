import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/template_provider.dart';

/// Origin of a pathway shown in [RoadmapPreviewScreen].
enum PathwayOrigin {
  ai,
  template;

  String get storageValue => switch (this) {
    PathwayOrigin.ai => 'ai',
    PathwayOrigin.template => 'template',
  };

  String get badgeLabel => switch (this) {
    PathwayOrigin.ai => 'Personalized AI',
    PathwayOrigin.template => 'Curated Template',
  };
}

/// Full preview screen letting users inspect pathway metadata, expandable
/// safety notes, phases, milestones, and tasks before starting a pathway.
class RoadmapPreviewScreen extends ConsumerStatefulWidget {
  const RoadmapPreviewScreen({
    super.key,
    required this.roadmap,
    required this.origin,
    this.fallbackNotice,
    this.onStarted,
  });

  final Roadmap roadmap;
  final PathwayOrigin origin;
  final String? fallbackNotice;

  /// Optional callback invoked after starting in non-GoRouter test harnesses.
  final VoidCallback? onStarted;

  static const String defaultNonMedicalNotice =
      'BloomPath provides general wellness and daily habit guidance only. '
      'It is not medical advice and never diagnoses, treats, or replaces '
      'guidance from a qualified healthcare professional.';

  @override
  ConsumerState<RoadmapPreviewScreen> createState() =>
      _RoadmapPreviewScreenState();
}

class _RoadmapPreviewScreenState extends ConsumerState<RoadmapPreviewScreen> {
  bool _isStarting = false;
  String? _errorMessage;

  Future<void> _handleStartPathway() async {
    if (_isStarting) return;

    var authState = ref.read(authStateProvider);
    if (authState.isLoading) {
      await ref.read(authStateProvider.future);
      if (!mounted) return;
      authState = ref.read(authStateProvider);
    }

    final user = authState.valueOrNull;
    if (user == null || user.id.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Please sign in before starting this pathway.';
      });
      return;
    }

    setState(() {
      _isStarting = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(roadmapProvider.notifier)
          .startPathway(widget.roadmap, source: widget.origin.storageValue);
      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      ref.read(selectedTabIndexProvider.notifier).setIndex(2);

      final router = GoRouter.maybeOf(context);
      if (router != null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        router.go('/pathways');
      } else if (widget.onStarted != null) {
        widget.onStarted!();
      } else {
        Navigator.of(context).pop(widget.roadmap.title);
      }

      messenger.showSnackBar(
        SnackBar(content: Text('Started "${widget.roadmap.title}"')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is StateError
          ? error.message
          : 'Could not save this pathway right now. Please try again.';
      setState(() {
        _isStarting = false;
        _errorMessage = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authStateProvider);
    ref.watch(roadmapProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final roadmap = widget.roadmap;

    final categoryLabel =
        exploreCategoryLabels[roadmap.categoryType] ?? roadmap.category;
    final totalTasks = roadmap.phases.fold<int>(
      0,
      (sum, phase) => sum + phase.tasks.length,
    );
    final rawDisclaimer = roadmap.safetyDisclaimer.trim();
    final hasFallbackNotice =
        widget.fallbackNotice != null &&
        widget.fallbackNotice!.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Pathway Preview')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasFallbackNotice) ...[
                    Container(
                      key: const Key('preview_fallback_notice'),
                      padding: AppSpacing.cardPadding,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkSecondaryContainer
                            : AppColors.lightSecondaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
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
                              widget.fallbackNotice!.trim(),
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
                  ],
                  _HeaderSummaryCard(
                    roadmap: roadmap,
                    categoryLabel: categoryLabel,
                    origin: widget.origin,
                    totalTasks: totalTasks,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _SafetyNotesCard(
                    disclaimer: rawDisclaimer,
                    fallbackNotice:
                        RoadmapPreviewScreen.defaultNonMedicalNotice,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (roadmap.phases.isEmpty && roadmap.milestones.isEmpty)
                    Card(
                      child: Padding(
                        padding: AppSpacing.cardPadding,
                        child: Text(
                          'No detailed phases are included in this preview.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    RoadmapPlanDetails(
                      roadmap: roadmap,
                      showHeader: false,
                      showSafetyDisclaimer: false,
                    ),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm + 4,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        key: const Key('start_pathway_error'),
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusMd,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    FilledButton.icon(
                      key: const Key('start_pathway_button'),
                      onPressed: _isStarting ? null : _handleStartPathway,
                      icon: _isStarting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        _isStarting
                            ? 'Starting Pathway...'
                            : 'Start This Pathway',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderSummaryCard extends StatelessWidget {
  const _HeaderSummaryCard({
    required this.roadmap,
    required this.categoryLabel,
    required this.origin,
    required this.totalTasks,
  });

  final Roadmap roadmap;
  final String categoryLabel;
  final PathwayOrigin origin;
  final int totalTasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final description = roadmap.description.trim();
    final audience = roadmap.targetAudience.trim();

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Container(
                  key: const Key('pathway_origin_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 4,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: origin == PathwayOrigin.ai
                        ? colorScheme.primaryContainer
                        : colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        origin == PathwayOrigin.ai
                            ? Icons.auto_awesome_rounded
                            : Icons.verified_outlined,
                        size: 14,
                        color: origin == PathwayOrigin.ai
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        origin.badgeLabel,
                        style: textTheme.labelMedium?.copyWith(
                          color: origin == PathwayOrigin.ai
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  key: const Key('preview_duration_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 4,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        '${roadmap.estimatedDurationWeeks} week plan',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 4,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Text(
                    categoryLabel,
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + 4),
            Text(roadmap.title, style: textTheme.headlineSmall),
            if (description.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                description,
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
            if (audience.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      audience,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm + 4),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                _MetricTag(
                  icon: Icons.layers_outlined,
                  label:
                      '${roadmap.phases.length} ${roadmap.phases.length == 1 ? 'phase' : 'phases'}',
                ),
                _MetricTag(
                  icon: Icons.check_circle_outline_rounded,
                  label: '$totalTasks ${totalTasks == 1 ? 'task' : 'tasks'}',
                ),
                if (roadmap.milestones.isNotEmpty)
                  _MetricTag(
                    icon: Icons.flag_outlined,
                    label:
                        '${roadmap.milestones.length} ${roadmap.milestones.length == 1 ? 'milestone' : 'milestones'}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTag extends StatelessWidget {
  const _MetricTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colorScheme.primary),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SafetyNotesCard extends StatelessWidget {
  const _SafetyNotesCard({
    required this.disclaimer,
    required this.fallbackNotice,
  });

  final String disclaimer;
  final String fallbackNotice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final warningAccent = isDark ? AppColors.warningDark : AppColors.warning;
    final warningContainer = isDark
        ? AppColors.warningContainerDark
        : AppColors.warningContainerLight;

    return Card(
      color: warningContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        side: BorderSide(color: warningAccent.withValues(alpha: 0.35)),
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const Key('safety_notes_expansion'),
          tilePadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          leading: Icon(Icons.health_and_safety_outlined, color: warningAccent),
          iconColor: colorScheme.onSurface,
          collapsedIconColor: colorScheme.onSurfaceVariant,
          title: Text(
            'Safety Notes & Limitations',
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          subtitle: Text(
            'Tap to read wellness scope',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                disclaimer.isNotEmpty ? disclaimer : fallbackNotice,
                key: const Key('safety_notes_content'),
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  height: 1.45,
                ),
              ),
            ),
            if (disclaimer.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs + 2),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'General wellness only — does not provide medical diagnosis or professional clinical advice.',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
