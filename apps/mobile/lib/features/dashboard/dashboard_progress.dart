import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

import 'dashboard_provider.dart';

class ProgressCard extends StatelessWidget {
  const ProgressCard({super.key, required this.progress});

  final DailyProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = colors.onPrimaryContainer;
    final title = progress.allDone ? 'All done for today' : 'Today’s progress';
    final count = '${progress.handled}/${progress.total} done';
    final percent = '${progress.percent}%';
    final details = progress.total == 0
        ? 'No tasks scheduled today'
        : '${progress.completed} completed · ${progress.skipped} skipped';

    return Semantics(
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      label:
          '$title, ${progress.handled} of ${progress.total} done, $percent, $details',
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          gradient: LinearGradient(
            colors: [colors.primaryContainer, colors.secondaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CustomPaint(
          painter: _Blossom(ink),
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 96,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: progress.fraction),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) =>
                            CircularProgressIndicator(
                              value: value,
                              strokeWidth: 9,
                              strokeCap: StrokeCap.round,
                              color: colors.primary,
                              backgroundColor: ink.withValues(alpha: 0.14),
                            ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            percent,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(color: ink),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        count,
                        style: theme.textTheme.headlineLarge?.copyWith(
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        details,
                        style: theme.textTheme.bodySmall?.copyWith(color: ink),
                      ),
                      if (progress.allDone) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Take a moment for yourself.',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: ink,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A quiet five-petal motif drawn from the BloomPath mark.
class _Blossom extends CustomPainter {
  const _Blossom(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.07);
    final petal = Path()
      ..moveTo(0, -8)
      ..cubicTo(-52, -56, -8, -90, 0, -99)
      ..cubicTo(8, -90, 52, -56, 0, -8);
    canvas.save();
    canvas.translate(size.width - 6, 26);
    for (var i = 0; i < 5; i++) {
      canvas.drawPath(petal, paint);
      canvas.rotate(math.pi * 2 / 5);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Blossom oldDelegate) => oldDelegate.color != color;
}

class PathwayStrip extends StatelessWidget {
  const PathwayStrip({
    super.key,
    required this.paths,
    required this.tasks,
    required this.onTap,
  });

  final List<PersistedPathway> paths;
  final Map<String, List<DailyTask>> tasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const gap = AppSpacing.sm + AppSpacing.xs;
        final tileWidth = switch (paths.length) {
          1 => width,
          2 => math.min(width, math.max((width - gap) / 2, scaler.scale(156))),
          _ => math.min(width, scaler.scale(208)),
        };
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (final path in paths)
                  SizedBox(
                    width: tileWidth,
                    child: _PathwayCard(
                      path: path,
                      progress: DailyProgress(tasks[path.id] ?? const []),
                      onTap: onTap,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PathwayCard extends StatelessWidget {
  const _PathwayCard({
    required this.path,
    required this.progress,
    required this.onTap,
  });
  final PersistedPathway path;
  final DailyProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final category =
        exploreCategoryLabels[path.roadmap.categoryType] ??
        path.roadmap.category;
    final origin = path.isAiGenerated ? 'AI' : 'Curated';
    final count = '${progress.handled}/${progress.total}';
    return Semantics(
      button: true,
      label:
          '${path.roadmap.title}, $category, $origin, $count done today. Open My Pathways',
      excludeSemantics: true,
      onTap: onTap,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm + AppSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusPill,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Text(
                            '$category · $origin',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  path.roadmap.title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: progress.fraction,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusPill,
                        ),
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(count, style: theme.textTheme.labelMedium),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
