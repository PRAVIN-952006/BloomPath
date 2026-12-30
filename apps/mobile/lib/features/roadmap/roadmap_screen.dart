import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/features/explore/template_detail_sheet.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Displays active, paused, and archived pathways persisted for the user.
class RoadmapScreen extends ConsumerWidget {
  const RoadmapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roadmapState = ref.watch(roadmapProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    if (roadmapState.isLoading && roadmapState.pathways.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (roadmapState.errorMessage != null && roadmapState.pathways.isEmpty) {
      return Center(
        child: Padding(
          padding: AppSpacing.screenPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: colorScheme.error),
              const SizedBox(height: AppSpacing.md),
              Text(
                roadmapState.errorMessage!,
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.tonal(
                onPressed: () => ref.read(roadmapProvider.notifier).refresh(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (roadmapState.pathways.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.route_outlined, size: 56, color: colorScheme.primary),
              const SizedBox(height: AppSpacing.md),
              Text(
                'No pathways started yet',
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Explore curated routines or generate a custom pathway to track your multi-week habits here.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.tonalIcon(
                key: const Key('empty_pathways_explore_button'),
                onPressed: () {
                  ref.read(selectedTabIndexProvider.notifier).setIndex(1);
                  GoRouter.maybeOf(context)?.go('/explore');
                },
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Browse Explore'),
              ),
            ],
          ),
        ),
      );
    }

    final active = roadmapState.activePathways;
    final paused = roadmapState.pausedPathways;
    final archived = roadmapState.archivedPathways;
    final completed = roadmapState.completedPathways;

    return RefreshIndicator(
      onRefresh: () => ref.read(roadmapProvider.notifier).refresh(),
      child: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          if (active.isNotEmpty) ...[
            _SectionHeading(title: 'Active', count: active.length),
            const SizedBox(height: AppSpacing.sm),
            ...active.map(
              (pathway) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
                child: _PersistedPathwayCard(
                  pathway: pathway,
                  isBusy: roadmapState.isMutating,
                ),
              ),
            ),
          ],
          if (paused.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SectionHeading(title: 'Paused', count: paused.length),
            const SizedBox(height: AppSpacing.sm),
            ...paused.map(
              (pathway) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
                child: _PersistedPathwayCard(
                  pathway: pathway,
                  isBusy: roadmapState.isMutating,
                ),
              ),
            ),
          ],
          if (completed.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SectionHeading(title: 'Completed', count: completed.length),
            const SizedBox(height: AppSpacing.sm),
            ...completed.map(
              (pathway) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
                child: _PersistedPathwayCard(
                  pathway: pathway,
                  isBusy: roadmapState.isMutating,
                ),
              ),
            ),
          ],
          if (archived.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SectionHeading(title: 'Archived', count: archived.length),
            const SizedBox(height: AppSpacing.sm),
            ...archived.map(
              (pathway) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
                child: _PersistedPathwayCard(
                  pathway: pathway,
                  isBusy: roadmapState.isMutating,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Text(
          title,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          '($count)',
          style: textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _PersistedPathwayCard extends ConsumerWidget {
  const _PersistedPathwayCard({required this.pathway, required this.isBusy});

  final PersistedPathway pathway;
  final bool isBusy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final roadmap = pathway.roadmap;
    final isArchived = pathway.status == PathwayStatus.archived;

    return Card(
      key: Key('persisted_pathway_${pathway.id}'),
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.xs + 2,
              runSpacing: AppSpacing.xs,
              children: [
                _BadgePill(
                  icon: pathway.isAiGenerated
                      ? Icons.auto_awesome_rounded
                      : Icons.verified_outlined,
                  label: pathway.isAiGenerated
                      ? 'Personalized AI'
                      : 'Curated Template',
                  backgroundColor: pathway.isAiGenerated
                      ? colorScheme.primaryContainer
                      : colorScheme.secondaryContainer,
                  foregroundColor: pathway.isAiGenerated
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSecondaryContainer,
                ),
                _BadgePill(
                  icon: Icons.schedule_rounded,
                  label: '${roadmap.estimatedDurationWeeks} week plan',
                  backgroundColor: colorScheme.surfaceContainer,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
                _BadgePill(
                  label: _statusLabel(pathway.status),
                  backgroundColor: isArchived
                      ? colorScheme.surfaceContainerHigh
                      : colorScheme.surfaceContainer,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(roadmap.title, style: textTheme.titleMedium),
            if (roadmap.description.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                roadmap.description.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${pathway.taskCount} ${pathway.taskCount == 1 ? 'task' : 'tasks'} · '
              '${roadmap.phases.length} ${roadmap.phases.length == 1 ? 'phase' : 'phases'}',
              style: textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openPlanSheet(context),
                  icon: const Icon(Icons.list_alt_rounded, size: 18),
                  label: const Text('View Plan'),
                ),
                if (!isArchived)
                  TextButton.icon(
                    key: Key('archive_pathway_${pathway.id}'),
                    onPressed: isBusy ? null : () => _archive(context, ref),
                    icon: const Icon(Icons.archive_outlined, size: 18),
                    label: const Text('Archive'),
                  ),
                TextButton.icon(
                  key: Key('delete_pathway_${pathway.id}'),
                  onPressed: isBusy ? null : () => _delete(context, ref),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  label: Text(
                    'Delete',
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openPlanSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: RoadmapPlanDetails(roadmap: pathway.roadmap),
      ),
    );
  }

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(roadmapProvider.notifier).archivePathway(pathway.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Archived "${pathway.roadmap.title}"')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not archive pathway.')),
      );
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(roadmapProvider.notifier).deletePathway(pathway.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted "${pathway.roadmap.title}"')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete pathway.')),
      );
    }
  }

  static String _statusLabel(PathwayStatus status) => switch (status) {
    PathwayStatus.active => 'Active',
    PathwayStatus.paused => 'Paused',
    PathwayStatus.archived => 'Archived',
    PathwayStatus.completed => 'Completed',
  };
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData? icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foregroundColor),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
