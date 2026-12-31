import 'package:flutter/material.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/widgets/task_card.dart';

import 'dashboard_provider.dart';

enum _Action { skip, modify, reminder }

class DashboardTask extends StatelessWidget {
  const DashboardTask({
    super.key,
    required this.item,
    required this.pathway,
    required this.onToggle,
    required this.onSkip,
    required this.onEdit,
  });

  final DailyTask item;
  final String pathway;
  final VoidCallback onToggle;
  final VoidCallback onSkip;
  final bool Function(Task) onEdit;

  @override
  Widget build(BuildContext context) {
    final task = item.task;
    final reminder = [task.customReminderTime, task.recommendedTime]
        .whereType<String>()
        .map((s) => s.trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => 'Anytime');
    final time = _parseTime(reminder);
    final skipped = item.status == CheckIn.skipped;

    return TaskCard(
      title: task.title,
      pathwayLabel: pathway,
      durationMinutes: task.durationMinutes,
      reminderTime: time?.format(context) ?? reminder.replaceAll('_', ' '),
      isCompleted: item.status == CheckIn.completed,
      isSkipped: skipped,
      onToggle: onToggle,
      trailing: PopupMenuButton<_Action>(
        tooltip: 'Actions for ${task.title}',
        icon: const Icon(Icons.more_horiz_rounded),
        itemBuilder: (_) => [
          _option(
            _Action.skip,
            skipped ? Icons.undo_rounded : Icons.skip_next_outlined,
            skipped ? 'Undo skip' : 'Skip',
          ),
          _option(_Action.modify, Icons.edit_outlined, 'Modify Task'),
          _option(
            _Action.reminder,
            Icons.notifications_outlined,
            'Edit Reminder',
          ),
        ],
        onSelected: (action) async {
          switch (action) {
            case _Action.skip:
              onSkip();
            case _Action.modify:
              final preview = await showDialog<Task>(
                context: context,
                builder: (_) => _ModifyTask(task),
              );
              if (context.mounted && preview != null) {
                onEdit(preview);
              }
            case _Action.reminder:
              final picked = await showTimePicker(
                context: context,
                initialTime: time ?? TimeOfDay.now(),
                helpText: 'Edit Reminder',
                confirmText: 'Preview',
              );
              if (!context.mounted || picked == null) return;
              final value =
                  '${picked.hour}:${picked.minute.toString().padLeft(2, '0')}';
              if (!onEdit(task.copyWith(customReminderTime: value))) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Preview for today only. No notification scheduled.',
                    ),
                  ),
                );
          }
        },
      ),
    );
  }

  PopupMenuItem<_Action> _option(_Action action, IconData icon, String label) {
    return PopupMenuItem(
      value: action,
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Flexible(child: Text(label)),
        ],
      ),
    );
  }
}

// Templates may use 24-hour times or free text such as "After warm-up".
TimeOfDay? _parseTime(String value) {
  final match = RegExp(
    r'^(\d{1,2}):([0-5]\d)\s*(am|pm)?$',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null) return null;
  var hour = int.parse(match[1]!);
  if (match[3] != null) {
    if (hour < 1 || hour > 12) return null;
    hour = hour % 12 + (match[3]!.toLowerCase() == 'pm' ? 12 : 0);
  }
  if (hour > 23) return null;
  return TimeOfDay(hour: hour, minute: int.parse(match[2]!));
}

class _ModifyTask extends StatefulWidget {
  const _ModifyTask(this.task);

  final Task task;

  @override
  State<_ModifyTask> createState() => _ModifyTaskState();
}

class _ModifyTaskState extends State<_ModifyTask> {
  final form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    var title = task.title;
    var minutes = task.durationMinutes;
    return AlertDialog(
      scrollable: true,
      title: const Text('Modify Task'),
      content: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Preview changes for today only.'),
            if (task.easierVariation?.trim().isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  task.easierVariation!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              initialValue: title,
              decoration: const InputDecoration(labelText: 'Task name'),
              textInputAction: TextInputAction.next,
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter a task name' : null,
              onSaved: (s) => title = s!.trim(),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              initialValue: '$minutes',
              decoration: const InputDecoration(labelText: 'Minutes'),
              keyboardType: TextInputType.number,
              validator: (s) {
                final value = int.tryParse(s ?? '');
                return value == null || value < 0 || value > 1440
                    ? 'Enter 0–1440'
                    : null;
              },
              onSaved: (s) => minutes = int.parse(s!),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            Navigator.pop(
              context,
              task.copyWith(title: title, durationMinutes: minutes),
            );
          },
          child: const Text('Apply for today'),
        ),
      ],
    );
  }
}
