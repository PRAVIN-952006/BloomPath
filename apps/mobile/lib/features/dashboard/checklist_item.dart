import 'package:bloompath/widgets/task_card.dart';
import 'package:flutter/material.dart';
import 'daily_tasks.dart';

enum _Action { skip, rename, reminder }

class ChecklistItem extends StatelessWidget {
  const ChecklistItem({super.key, required this.item, required this.onEdit});
  final DailyTask item;
  final ValueChanged<TaskEdit> onEdit;

  void _update({TaskState? state, String? title, String? reminder}) {
    onEdit((
      state: state ?? item.edit?.state,
      title: title ?? item.edit?.title,
      reminder: reminder ?? item.edit?.reminder,
    ));
  }

  Future<void> _action(BuildContext context, _Action action) async {
    switch (action) {
      case _Action.skip:
        _update(
          state: item.state == TaskState.skipped
              ? TaskState.pending
              : TaskState.skipped,
        );
      case _Action.rename:
        var draft = item.title;
        final value = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Modify task'),
            content: TextFormField(
              initialValue: item.title,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Task name',
                helperText: 'For today on this screen only',
                helperMaxLines: 2,
              ),
              onChanged: (value) => draft = value,
              onFieldSubmitted: (value) {
                if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim());
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (draft.trim().isNotEmpty) Navigator.pop(ctx, draft.trim());
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (context.mounted && value != null) _update(title: value);
      case _Action.reminder:
        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.now(),
          helpText: 'Edit reminder · preview only',
        );
        if (!context.mounted || time == null) return;
        _update(reminder: time.format(context));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Time updated for today. No notification was scheduled.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final skipped = item.state == TaskState.skipped;
    return TaskCard(
      title: item.title,
      pathwayLabel: item.path.roadmap.title,
      durationMinutes: item.task.durationMinutes,
      reminderTime: item.reminder,
      isCompleted: item.state == TaskState.done,
      isSkipped: skipped,
      onToggle: () => _update(
        state: item.state == TaskState.pending
            ? TaskState.done
            : TaskState.pending,
      ),
      actions: PopupMenuButton<_Action>(
        tooltip: 'Actions for ${item.title}',
        icon: const Icon(Icons.more_horiz_rounded),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 180),
        onSelected: (value) => _action(context, value),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: _Action.skip,
            child: Text(skipped ? 'Resume task' : 'Skip'),
          ),
          const PopupMenuItem(
            value: _Action.rename,
            child: Text('Modify task'),
          ),
          const PopupMenuItem(
            value: _Action.reminder,
            child: Text('Edit reminder'),
          ),
        ],
      ),
    );
  }
}
