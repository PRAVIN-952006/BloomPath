import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'daily_tasks.dart';

class PathwayStrip extends StatelessWidget {
  const PathwayStrip({super.key, required this.paths, required this.onOpen});
  final Map<PersistedPathway, List<DailyTask>> paths;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 16;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        spacing: 12,
        children: [
          for (final entry in paths.entries)
            _PathwayTile(
              path: entry.key,
              tasks: entry.value,
              onOpen: onOpen,
              width: large ? 254 : 212,
            ),
        ],
      ),
    );
  }
}

class _PathwayTile extends StatelessWidget {
  const _PathwayTile({
    required this.path,
    required this.tasks,
    required this.onOpen,
    required this.width,
  });
  final PersistedPathway path;
  final List<DailyTask> tasks;
  final VoidCallback onOpen;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final roadmap = path.roadmap;
    final (icon, base, bright) = switch (roadmap.categoryType) {
      RoadmapCategory.fitness || RoadmapCategory.ergonomics => (
        Icons.directions_run_rounded,
        const Color(0xff93420d),
        const Color(0xffffbb80),
      ),
      RoadmapCategory.hydration || RoadmapCategory.eyecare => (
        Icons.water_drop_rounded,
        const Color(0xff125b92),
        const Color(0xff91d6ff),
      ),
      RoadmapCategory.sleep ||
      RoadmapCategory.study ||
      RoadmapCategory.mental => (
        Icons.nights_stay_rounded,
        const Color(0xff6441a7),
        const Color(0xffc6b1ff),
      ),
      RoadmapCategory.skincare || RoadmapCategory.haircare => (
        Icons.local_florist_outlined,
        const Color(0xff973a5a),
        const Color(0xffffacce),
      ),
      _ => (
        Icons.eco_outlined,
        const Color(0xff086052),
        const Color(0xff64e2b7),
      ),
    };
    final ink = dark ? bright : base;
    final handled = tasks.where((t) => t.state != TaskState.pending).length;
    final progress = tasks.isEmpty ? 0.0 : handled / tasks.length;
    final category = roadmap.category.trim();
    final label = category.isEmpty
        ? 'Wellness'
        : category[0].toUpperCase() + category.substring(1);

    return SizedBox(
      width: width,
      child: Material(
        color: Color.alphaBlend(
          ink.withValues(alpha: dark ? 0.12 : 0.08),
          theme.colorScheme.surfaceContainerLowest,
        ),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 19, color: ink),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(Icons.arrow_outward_rounded, size: 17, color: ink),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  roadmap.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(6),
                        color: ink,
                        backgroundColor: ink.withValues(alpha: .14),
                        semanticsLabel: "Today's progress",
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      tasks.isEmpty ? 'Rest day' : '$handled/${tasks.length}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
