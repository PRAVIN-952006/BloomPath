import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/widgets/streak_pill.dart';

import 'dashboard_progress.dart';
import 'dashboard_provider.dart';
import 'dashboard_task.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roadmap = ref.watch(roadmapProvider);
    final paths = roadmap.activePathways;
    final tasks = ref.watch(dashboardProvider).values;
    final progress = DailyProgress(tasks);
    final notifier = ref.read(dashboardProvider.notifier);
    final byPath = <String, List<DailyTask>>{};
    for (final item in tasks) {
      (byPath[item.id.pathway] ??= []).add(item);
    }

    Future<void> refresh() => ref.read(roadmapProvider.notifier).refresh();

    void navigate(String route, int tab) {
      ref.read(selectedTabIndexProvider.notifier).setIndex(tab);
      context.go(route);
    }

    void checkIn(DailyTask item, {bool skip = false}) {
      final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
      if (skip) {
        notifier.skip(item);
      } else {
        notifier.toggle(item);
      }

      // The last check-in can be several screens below the celebration.
      // Keep Undo on the dashboard even if the row scrolls out of view.
      if (item.status != CheckIn.pending) return;
      final updated = ref.read(dashboardProvider);
      final last = updated[item.id];
      if (last == null || !DailyProgress(updated.values).allDone) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Text('You’ve checked in on every task.'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (context.mounted) notifier.toggle(last);
            },
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: AppSpacing.screenPadding,
            children: [
              const _Greeting(),
              const SizedBox(height: AppSpacing.md),
              if (roadmap.isLoading && paths.isEmpty)
                const LinearProgressIndicator(
                  semanticsLabel: 'Loading pathways',
                )
              else if (roadmap.errorMessage != null)
                _Notice(
                  icon: Icons.cloud_off_rounded,
                  title: 'Couldn’t refresh your pathways',
                  message: roadmap.errorMessage!,
                  action: 'Retry',
                  onPressed: refresh,
                )
              else if (paths.isEmpty)
                _Notice(
                  icon: Icons.spa_outlined,
                  title: 'Start with one small habit',
                  message:
                      'Choose a pathway that fits your day. Your daily steps will appear here.',
                  action: 'Explore pathways',
                  onPressed: () => navigate('/explore', 1),
                ),
              if (paths.isNotEmpty) ...[
                if (roadmap.errorMessage != null)
                  const SizedBox(height: AppSpacing.md),
                ProgressCard(progress: progress),
                const _Heading('Active pathways'),
                PathwayStrip(
                  paths: paths,
                  tasks: byPath,
                  onTap: () => navigate('/pathways', 2),
                ),
                if (tasks.isNotEmpty) ...[
                  const _Heading('Today’s checklist'),
                  for (final path in paths)
                    for (final item in byPath[path.id] ?? const <DailyTask>[])
                      Padding(
                        key: ValueKey(item.id),
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.sm + AppSpacing.xs,
                        ),
                        child: DashboardTask(
                          item: item,
                          pathway: path.roadmap.title,
                          onToggle: () => checkIn(item),
                          onSkip: () => checkIn(item, skip: true),
                          onEdit: (task) => notifier.edit(item, task),
                        ),
                      ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(dashboardTimeProvider);
    final profile = ref.watch(userProfileProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final name =
        [profile?.displayName, user?.displayName, user?.email?.split('@').first]
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty && s.toLowerCase() != 'null')
            .firstOrNull;
    final period = switch (now.hour) {
      < 12 => 'morning',
      < 18 => 'afternoon',
      _ => 'evening',
    };
    final theme = Theme.of(context);
    final date = Text(
      MaterialLocalizations.of(context).formatMediumDate(now),
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final greeting = Text(
      name == null ? 'Good $period' : 'Good $period, $name',
      style: theme.textTheme.headlineSmall,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final streak = StreakPill(streakDays: profile?.streakDays ?? 0);
    if (MediaQuery.textScalerOf(context).scale(20) > 23) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: date),
              Flexible(child: streak),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          greeting,
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              date,
              const SizedBox(height: AppSpacing.xs),
              greeting,
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.44,
          ),
          child: streak,
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.lg,
        bottom: AppSpacing.sm + AppSpacing.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            CircleAvatar(
              radius: AppSpacing.xl,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(
                icon,
                color: theme.colorScheme.onPrimaryContainer,
                size: AppSpacing.xl,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(onPressed: onPressed, child: Text(action)),
          ],
        ),
      ),
    );
  }
}
